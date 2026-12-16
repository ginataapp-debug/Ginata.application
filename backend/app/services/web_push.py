"""Web Push for the owner inbox. Only a generic wake-up leaves Ginata."""
import asyncio
import base64
import hashlib
import json
import logging
import re
import time
from datetime import datetime, timedelta, timezone
from urllib.parse import urlsplit

import http_ece
import requests
from cryptography.fernet import Fernet, InvalidToken
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.kdf.hkdf import HKDF
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from py_vapid import Vapid
from sqlalchemy import Column, DateTime, ForeignKey, Integer, String, Text, delete, event, func, select, update

from backend.app.api.deps import bearer_scheme, get_current_owner
from backend.app.core.config import settings
from backend.app.core.database import Base, SessionLocal, get_db
from backend.app.core.security import hash_auth_token
from backend.app.models.models import HostNotification, HostSession, HostUser, Organization


class WebPushDevice(Base):
    __tablename__ = "web_push_devices"
    id = Column(String(64), primary_key=True)
    session_id = Column(String(36), ForeignKey("host_sessions.id", ondelete="CASCADE"), nullable=False, index=True)
    subscription = Column(Text, nullable=False)
    delivered_at = Column(DateTime, nullable=False)
    retry_at = Column(DateTime, nullable=False)
    tested_at = Column(DateTime)
    failures = Column(Integer, default=0, nullable=False)


router = APIRouter(prefix="/notifications/browser", tags=["Notifications"])
log = logging.getLogger("uvicorn.error")
_wake = None


def now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


def _key(context):
    # Separate the stable application signing identity from subscription encryption.
    return HKDF(algorithm=hashes.SHA256(), length=32, salt=None,
                info=b"ginata-web-push-v1/" + context).derive(settings.SECRET_KEY.encode())


def _signer():
    for attempt in range(256):
        try:
            scalar = int.from_bytes(_key(b"vapid" + bytes([attempt])), "big")
            return Vapid(private_key=ec.derive_private_key(scalar, ec.SECP256R1()))
        except ValueError:
            continue
    raise RuntimeError("Push signing unavailable")


def _vault():
    return Fernet(base64.urlsafe_b64encode(_key(b"device")))


def _decode(raw):
    return base64.urlsafe_b64decode(raw + "=" * (-len(raw) % 4))


class Subscription(BaseModel):
    model_config = ConfigDict(extra="forbid")
    endpoint: str = Field(max_length=2048)
    p256dh: str = Field(max_length=90)
    auth: str = Field(max_length=24)

    def validate_device(self):
        try:
            u = urlsplit(self.endpoint)
            if (u.scheme != "https" or not re.fullmatch(
                r"(?:fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|(?:[a-z0-9-]+\.)?push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)",
                u.netloc
            ) or not re.fullmatch(r"/[a-zA-Z0-9_:/=.~-]+", u.path) or u.query or u.fragment
                or any(ord(c) <= 32 for c in self.endpoint)):
                raise ValueError
            if not re.fullmatch(r"[A-Za-z0-9_-]{87}", self.p256dh) or not re.fullmatch(r"[A-Za-z0-9_-]{22}", self.auth):
                raise ValueError
            ec.EllipticCurvePublicKey.from_encoded_point(ec.SECP256R1(), _decode(self.p256dh))
            if len(_decode(self.auth)) != 16:
                raise ValueError
        except ValueError:
            raise HTTPException(422, "Unsupported browser subscription.") from None
        return self

    @property
    def fingerprint(self):
        return hashlib.sha256(self.endpoint.encode()).hexdigest()


def send_device(sealed, *, test=False):
    """No redirects, guest data, session tokens or subscription URLs in logs."""
    try:
        device = Subscription.model_validate_json(_vault().decrypt(sealed.encode())).validate_device()
        audience = "https://" + urlsplit(device.endpoint).netloc
        headers = _signer().sign({"aud": audience, "sub": "mailto:ginata.app@gmail.com",
                                  "exp": int(time.time()) + 3600})
        headers.update({"TTL": "300", "Urgency": "high", "Content-Encoding": "aes128gcm",
                        "Content-Type": "application/octet-stream", "Topic": "ginata-inbox"})
        payload = http_ece.encrypt(
            b'{"test":true}' if test else b'{"inbox":true}',
            private_key=ec.generate_private_key(ec.SECP256R1()),
            dh=_decode(device.p256dh), auth_secret=_decode(device.auth), version="aes128gcm",
        )
        response = requests.post(device.endpoint, headers=headers, data=payload, timeout=(3, 6),
                                 allow_redirects=False)
        return response.status_code
    except (InvalidToken, HTTPException, ValueError):
        return 410
    except Exception as exc:
        log.warning("Browser delivery interrupted (%s)", type(exc).__name__)
        return 503


def session_id(host=Depends(get_current_owner), auth=Depends(bearer_scheme), db=Depends(get_db)):
    sid = db.scalar(select(HostSession.id).where(
        HostSession.token_hash == hash_auth_token(auth.credentials),
        HostSession.host_id == host.id, HostSession.expires_at > now()))
    if not sid:
        raise HTTPException(401, "Sign in again.")
    return sid


@router.get("")
def config(sid=Depends(session_id), db=Depends(get_db)):
    key = _signer().public_key.public_bytes(serialization.Encoding.X962, serialization.PublicFormat.UncompressedPoint)
    ids = db.scalars(select(WebPushDevice.id).where(WebPushDevice.session_id == sid)).all()
    return {"key": base64.urlsafe_b64encode(key).decode().rstrip("="), "registered": ids}


@router.post("")
def register(data: Subscription, sid=Depends(session_id), db=Depends(get_db)):
    data.validate_device()
    stamp = now()
    # The same browser can change accounts. A different account must never inherit alerts.
    row = db.get(WebPushDevice, data.fingerprint, with_for_update=True)
    if not row or row.session_id != sid:
        if db.scalar(select(func.count()).select_from(WebPushDevice).where(WebPushDevice.session_id == sid)) >= 4:
            raise HTTPException(409, "This session has reached its device limit.")
        if not row:
            row = WebPushDevice(id=data.fingerprint)
            db.add(row)
        row.session_id, row.delivered_at = sid, stamp
    row.retry_at, row.failures = stamp, 0
    row.subscription = _vault().encrypt(data.model_dump_json().encode()).decode()
    db.commit()
    return {"registered": True}


class DeviceId(BaseModel):
    id: str = Field(pattern="^[0-9a-f]{64}$")


@router.post("/disable")
def disable(data: DeviceId, sid=Depends(session_id), db=Depends(get_db)):
    db.execute(delete(WebPushDevice).where(WebPushDevice.session_id == sid, WebPushDevice.id == data.id))
    db.commit()
    return {"registered": False}


@router.post("/test")
def send_test(data: DeviceId, sid=Depends(session_id), db=Depends(get_db)):
    device = db.scalar(select(WebPushDevice).where(
        WebPushDevice.id == data.id, WebPushDevice.session_id == sid).with_for_update())
    if not device:
        raise HTTPException(404, "Enable alerts on this browser first.")
    stamp = now()
    if device.tested_at and stamp - device.tested_at < timedelta(seconds=30):
        raise HTTPException(429, "Wait 30 seconds before sending another test.")
    device.tested_at = stamp
    sealed = device.subscription
    db.commit()
    code = send_device(sealed, test=True)
    if code in (404, 410):
        disable(data, sid, db)
        raise HTTPException(410, "Enable alerts again on this browser.")
    if not 200 <= code < 300:
        raise HTTPException(503, "The push service did not accept the alert.")
    return {"accepted": True}


def deliver_pending(factory=SessionLocal):
    # The durable inbox is also the retry source. Collapse bursts into one generic alert.
    stamp = now()
    d, n = WebPushDevice, HostNotification
    with factory() as db:
        newest = select(func.max(n.created_at)).where(
            n.organization_id == HostUser.organization_id, n.read_at.is_(None),
            n.created_at > d.delivered_at, n.created_at > stamp - timedelta(minutes=10),
        ).correlate(d, HostUser).scalar_subquery()
        jobs = db.execute(select(d.id, d.session_id, d.subscription, d.failures, newest)
            .join(HostSession, HostSession.id == d.session_id)
            .join(HostUser, HostUser.id == HostSession.host_id)
            .join(Organization, Organization.id == HostUser.organization_id)
            .where(d.retry_at <= stamp, HostSession.expires_at > stamp, HostUser.is_active.is_(True),
                   HostUser.role == "owner", Organization.is_active.is_(True), newest.is_not(None))
            .order_by(d.retry_at).limit(40).with_for_update(skip_locked=True, of=d)).all()
        if jobs:
            db.execute(update(d).where(d.id.in_([job[0] for job in jobs])).values(
                retry_at=stamp + timedelta(minutes=3)))
        db.commit()

    def deliver(job):
        key, sid, sealed, failures, checkpoint = job
        code = send_device(sealed)
        target = (d.id == key, d.session_id == sid, d.subscription == sealed)
        if code in (404, 410):
            change = delete(d).where(*target)
        elif 200 <= code < 300:
            change = update(d).where(*target).values(delivered_at=checkpoint, retry_at=now(), failures=0)
        else:
            change = update(d).where(*target).values(
                failures=failures + 1, retry_at=now() + timedelta(seconds=min(300, 15 * 2 ** min(5, failures))))
        with factory.begin() as db:
            db.execute(change)
    if jobs:
        from concurrent.futures import ThreadPoolExecutor
        with ThreadPoolExecutor(max_workers=6) as workers:
            list(workers.map(deliver, jobs))
    return len(jobs)


@event.listens_for(SessionLocal, "before_flush")
def _remember(session, *_):
    if any(isinstance(item, HostNotification) for item in session.new):
        session.info["new_inbox_item"] = True


@event.listens_for(SessionLocal, "after_commit")
def _committed(session):
    if session.info.pop("new_inbox_item", False) and _wake:
        loop, signal = _wake
        if not loop.is_closed():
            loop.call_soon_threadsafe(signal.set)


@event.listens_for(SessionLocal, "after_rollback")
def _rollback(session):
    session.info.pop("new_inbox_item", None)


async def run_worker():
    global _wake
    signal = asyncio.Event()
    _wake = (asyncio.get_running_loop(), signal)
    try:
        while True:
            signal.clear()
            try:
                if await asyncio.to_thread(deliver_pending) == 40:
                    continue
            except Exception as exc:
                log.warning("Browser delivery cycle failed (%s)", type(exc).__name__)
            try:
                await asyncio.wait_for(signal.wait(), timeout=45)
            except asyncio.TimeoutError:
                pass
    finally:
        _wake = None
