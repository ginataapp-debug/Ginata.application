import io
import re
import uuid
from pathlib import Path
from typing import Optional

import httpx
from fastapi import HTTPException
from PIL import Image, UnidentifiedImageError
from backend.app.core.config import settings

MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_DOCUMENT_BYTES = 20 * 1024 * 1024
FORMATS = {"JPEG": ("jpg", "image/jpeg"), "PNG": ("png", "image/png"), "WEBP": ("webp", "image/webp"), "GIF": ("gif", "image/gif")}
KEY_PATTERN = re.compile(r"^(?:[A-Za-z0-9\-]{1,64}_)?[a-f0-9]{32}\.(jpg|png|webp|gif)$")
DOC_KEY_PATTERN = re.compile(r"^documents/[A-Za-z0-9_\-]{1,160}\.(pdf|docx|csv)$")
SUPABASE_DOC_PREFIX = "supabase://"


def validate_image(data):
    if not data or len(data) > MAX_IMAGE_BYTES:
        raise HTTPException(400, "Choose an image up to 5MB")
    try:
        with Image.open(io.BytesIO(data)) as image:
            if image.format not in FORMATS or image.width * image.height > 25_000_000:
                raise HTTPException(400, "Choose a JPEG, PNG, WebP or GIF image up to 25 megapixels")
            image.verify()
            return FORMATS[image.format]
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError) as exc:
        raise HTTPException(400, "Invalid image file") from exc


def storage_headers():
    return {"Authorization": f"Bearer {settings.SUPABASE_SERVICE_ROLE_KEY}", "apikey": settings.SUPABASE_SERVICE_ROLE_KEY}


def supabase_storage_configured() -> bool:
    return bool(settings.SUPABASE_URL and settings.SUPABASE_SERVICE_ROLE_KEY)


def store_image(data, org_id=None):
    ext, content_type = validate_image(data)
    key = f"{uuid.uuid4().hex}.{ext}"
    if supabase_storage_configured():
        try:
            response = httpx.post(
                f"{settings.SUPABASE_URL}/storage/v1/object/{settings.SUPABASE_STORAGE_BUCKET}/{key}",
                headers={**storage_headers(), "Content-Type": content_type},
                content=data,
                timeout=30,
            )
            response.raise_for_status()
        except httpx.HTTPError as exc:
            raise HTTPException(503, "Image storage is unavailable. Please try again.") from exc
        return key, f"{settings.PUBLIC_API_BASE_URL}/api/v1/media/{key}"
    if org_id:
        key = f"{org_id}_{key}"
    try:
        settings.UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
        (settings.UPLOADS_DIR / key).write_bytes(data)
    except OSError as exc:
        raise HTTPException(503, "Image storage is unavailable") from exc
    return key, f"/uploads/{key}"


def delete_image(key: str) -> None:
    """Best-effort removal of a stored image from Supabase or local disk."""
    if not KEY_PATTERN.fullmatch(key):
        return
    if supabase_storage_configured():
        try:
            httpx.delete(
                f"{settings.SUPABASE_URL}/storage/v1/object/{settings.SUPABASE_STORAGE_BUCKET}/{key}",
                headers=storage_headers(),
                timeout=30,
            )
        except httpx.HTTPError:
            return
        return
    path = settings.UPLOADS_DIR / key
    try:
        path.unlink(missing_ok=True)
    except OSError:
        pass


def read_image(key):
    if not KEY_PATTERN.fullmatch(key):
        raise HTTPException(404, "Image not found")
    if not supabase_storage_configured():
        path = settings.UPLOADS_DIR / key
        if not path.is_file():
            raise HTTPException(404, "Image not found")
        data = path.read_bytes()
    else:
        try:
            with httpx.stream(
                "GET",
                f"{settings.SUPABASE_URL}/storage/v1/object/authenticated/{settings.SUPABASE_STORAGE_BUCKET}/{key}",
                headers=storage_headers(),
                timeout=30,
            ) as response:
                if response.status_code == 404:
                    raise HTTPException(404, "Image not found")
                response.raise_for_status()
                buffer = bytearray()
                for chunk in response.iter_bytes():
                    buffer.extend(chunk)
                    if len(buffer) > MAX_IMAGE_BYTES:
                        raise HTTPException(400, "Invalid image")
                data = bytes(buffer)
        except httpx.HTTPError as exc:
            raise HTTPException(503, "Image storage is unavailable") from exc
    _, content_type = validate_image(data)
    return data, content_type


def store_document(data: bytes, key: str, content_type: str) -> str:
    """Persist a generated PDF/DOCX/CSV to Supabase Storage when configured, or local disk otherwise."""
    if not data or len(data) > MAX_DOCUMENT_BYTES:
        raise HTTPException(400, "Document exceeds maximum allowed size")
    normalized_key = key if key.startswith("documents/") else f"documents/{key}"
    if not DOC_KEY_PATTERN.fullmatch(normalized_key):
        raise HTTPException(400, "Invalid document storage key")

    if supabase_storage_configured():
        try:
            response = httpx.post(
                f"{settings.SUPABASE_URL}/storage/v1/object/{settings.SUPABASE_STORAGE_BUCKET}/{normalized_key}",
                headers={**storage_headers(), "Content-Type": content_type, "x-upsert": "true"},
                content=data,
                timeout=30,
            )
            response.raise_for_status()
        except httpx.HTTPError as exc:
            raise HTTPException(503, "Document storage is unavailable. Please try again.") from exc
        return f"{SUPABASE_DOC_PREFIX}{normalized_key}"

    local_path = settings.DOCUMENTS_DIR / normalized_key.split("/", 1)[1]
    try:
        local_path.parent.mkdir(parents=True, exist_ok=True)
        local_path.write_bytes(data)
    except OSError as exc:
        raise HTTPException(503, "Document storage is unavailable. Please try again.") from exc
    return str(local_path)


def read_document(file_path_or_ref: str) -> Optional[bytes]:
    """Read once, distinguishing a missing original from an unavailable store."""
    if not file_path_or_ref:
        return None
    remote = file_path_or_ref.startswith(SUPABASE_DOC_PREFIX)
    if remote:
        object_key = file_path_or_ref[len(SUPABASE_DOC_PREFIX):]
    else:
        path = Path(file_path_or_ref)
        if path.resolve().is_relative_to(settings.DOCUMENTS_DIR.resolve()) and path.is_file():
            return path.read_bytes()
        # A legacy Render path can also have a migrated copy with the same name.
        object_key = f"documents/{path.name}"
    if not DOC_KEY_PATTERN.fullmatch(object_key):
        return None

    # Older versions kept a local cache for private objects. New writes go
    # straight to durable storage and do not depend on writable Render disk.
    cached = settings.DOCUMENTS_DIR / object_key.split("/", 1)[1]
    if supabase_storage_configured():
        try:
            response = httpx.get(
                f"{settings.SUPABASE_URL}/storage/v1/object/authenticated/{settings.SUPABASE_STORAGE_BUCKET}/{object_key}",
                headers=storage_headers(),
                timeout=30,
            )
            if response.status_code == 200:
                return response.content
            if response.status_code == 404:
                return None
            response.raise_for_status()
        except httpx.HTTPError as exc:
            if remote and cached.is_file():
                return cached.read_bytes()
            raise HTTPException(503, "Document storage is temporarily unavailable. Please retry.") from exc
    if remote:
        if cached.is_file():
            return cached.read_bytes()
        raise HTTPException(503, "Document storage is temporarily unavailable. Please retry.")
    return None
