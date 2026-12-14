from datetime import date, datetime, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Response
from pydantic import BaseModel, Field, EmailStr
from sqlalchemy import select, or_
from sqlalchemy.orm import Session, joinedload
from backend.app.api.deps import get_current_org_id, get_current_host
from backend.app.api.v1.staff import assigned_tasks, require_worker
from backend.app.api.v1.organization import _require_staff_plan
from backend.app.core.database import get_db
from backend.app.models.models import Guest, Property, Reservation, OperationalTask, HostUser, TaskMessage
from backend.app.schemas.schemas import ReservationResponse
from backend.app.services.staff_service import sync_turnover
from backend.app.services.audit_service import log_audit_event

router = APIRouter(tags=["Guests and Operations"])


def owned(db, model, record_id, org_id):
    record = db.scalar(select(model).where(model.id == record_id, model.organization_id == org_id))
    if record is None:
        raise HTTPException(404, "Record not found")
    return record


def task_response(db, task):
    data = {column.name: getattr(task, column.name) for column in OperationalTask.__table__.columns if column.name != "organization_id"}
    prop = db.get(Property, task.property_id) if task.property_id else None
    data["property_name"] = prop.name if prop else None
    return data


class TaskCreate(BaseModel):
    property_id: str | None = None
    reservation_id: str | None = None
    kind: Literal["cleaning", "maintenance", "inspection", "restock", "other"] = "other"
    title: str = Field(min_length=1, max_length=255, pattern=r"\S")
    notes: str | None = Field(default=None, max_length=10000)
    priority: Literal["low", "normal", "high"] = "normal"
    status: Literal["open", "in_progress", "done"] = "open"
    due_date: date | None = None
    assignee: str | None = Field(default=None, max_length=200)


class TaskUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=255, pattern=r"\S")
    notes: str | None = Field(default=None, max_length=10000)
    priority: Literal["low", "normal", "high"] | None = None
    status: Literal["open", "in_progress", "done"] | None = None
    due_date: date | None = None
    assignee: str | None = Field(default=None, max_length=200)
    kind: Literal["cleaning", "maintenance", "inspection", "restock", "other"] | None = None


@router.get("/tasks/today")
def today_operations(db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    today = date.today()
    reservations = db.scalars(
        select(Reservation)
        .where(
            Reservation.organization_id == org_id,
            or_(
                Reservation.reservation_status == "checked_in",
                (Reservation.reservation_status == "confirmed")
                & (Reservation.check_in_date <= today)
                & (Reservation.check_out_date >= today),
            ),
        )
        .options(
            joinedload(Reservation.property),
            joinedload(Reservation.unit),
            joinedload(Reservation.primary_guest),
        )
    ).all()

    def encode(items):
        # Nested property, unit and guest schemas also receive ORM objects.
        return [ReservationResponse.model_validate(item, from_attributes=True) for item in items]

    tasks = db.scalars(select(OperationalTask).where(OperationalTask.organization_id == org_id, OperationalTask.status.not_in(("done", "cancelled")), or_(OperationalTask.due_date <= today, OperationalTask.due_date.is_(None))).order_by(OperationalTask.due_date, OperationalTask.created_at)).all()
    return {"date": today, "arrivals": encode([r for r in reservations if r.check_in_date == today]), "departures": encode([r for r in reservations if r.check_out_date == today]), "in_house": encode([r for r in reservations if r.reservation_status == "checked_in" or r.check_in_date <= today < r.check_out_date]), "tasks": [task_response(db, t) for t in tasks]}


@router.get("/tasks")
def list_tasks(status: str | None = None, kind: str | None = None, property_id: str | None = None, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    query = select(OperationalTask).where(OperationalTask.organization_id == org_id)
    for name, value in (("status", status), ("kind", kind), ("property_id", property_id)):
        if value:
            query = query.where(getattr(OperationalTask, name) == value)
    return [task_response(db, t) for t in db.scalars(query.order_by(OperationalTask.due_date, OperationalTask.created_at.desc()))]


@router.post("/tasks", status_code=201)
def create_task(req: TaskCreate, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    if req.property_id:
        owned(db, Property, req.property_id, org_id)
    if req.reservation_id:
        res = owned(db, Reservation, req.reservation_id, org_id)
        if req.property_id and req.property_id != res.property_id:
            raise HTTPException(400, "Reservation belongs to another property")
    task = OperationalTask(organization_id=org_id, **req.model_dump(), completed_at=datetime.now(timezone.utc).replace(tzinfo=None) if req.status == "done" else None)
    db.add(task)
    db.commit()
    return task_response(db, task)


@router.patch("/tasks/{task_id}")
def update_task(task_id: str, req: TaskUpdate, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    task = owned(db, OperationalTask, task_id, org_id)
    for name, value in req.model_dump(exclude_unset=True).items():
        if value is None and name in ("title", "priority", "status", "kind"):
            raise HTTPException(400, "Task fields cannot be cleared")
        setattr(task, name, value)
    if "status" in req.model_fields_set:
        task.completed_at = datetime.now(timezone.utc).replace(tzinfo=None) if task.status == "done" else None
    db.commit()
    return task_response(db, task)


@router.delete("/tasks/{task_id}", status_code=204)
def delete_task(task_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    db.delete(owned(db, OperationalTask, task_id, org_id))
    db.commit()
    return Response(status_code=204)


@router.get("/tasks/{task_id}")
def get_task(task_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    task = owned(db, OperationalTask, task_id, org_id)
    return task_response(db, task)


class GuestCreate(BaseModel):
    first_name: str = Field(min_length=1, max_length=100)
    last_name: str = Field(min_length=1, max_length=100)
    email: str | None = Field(default=None, max_length=255)
    phone: str | None = Field(default=None, max_length=50)
    notes: str | None = Field(default=None, max_length=10000)


@router.post("/guests", response_model=dict, status_code=201)
def create_guest(guest_in: GuestCreate, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    """Create a new guest. Typically guests are created automatically when reservations are made,
    but this allows manual guest creation for testing or guest management."""
    from backend.app.models.models import Guest
    guest = Guest(
        organization_id=org_id,
        first_name=guest_in.first_name,
        last_name=guest_in.last_name,
        email=guest_in.email,
        phone=guest_in.phone,
        notes=guest_in.notes
    )
    db.add(guest)
    db.commit()
    db.refresh(guest)
    return guest_response(guest)


@router.delete("/guests/{guest_id}", status_code=204)
def delete_guest(guest_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    guest = owned(db, Guest, guest_id, org_id)
    db.delete(guest)
    db.commit()
    return Response(status_code=204)


@router.post("/reservations/{reservation_id}/check-in", response_model=ReservationResponse)
def check_in(reservation_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    res = db.scalar(select(Reservation).where(Reservation.id == reservation_id, Reservation.organization_id == org_id).with_for_update())
    if not res:
        raise HTTPException(404, "Reservation not found")
    if res.reservation_status != "confirmed":
        raise HTTPException(409, "Only a confirmed reservation can be checked in")
    res.reservation_status, res.checked_in_at = "checked_in", datetime.now(timezone.utc).replace(tzinfo=None)
    log_audit_event(db, org_id, "reservation", res.id, "checked_in", "Host", {})
    db.commit()
    return res


@router.post("/reservations/{reservation_id}/check-out", response_model=ReservationResponse)
def check_out(reservation_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    res = db.scalar(select(Reservation).where(Reservation.id == reservation_id, Reservation.organization_id == org_id).with_for_update())
    if not res:
        raise HTTPException(404, "Reservation not found")
    if res.reservation_status not in ("confirmed", "checked_in"):
        raise HTTPException(409, "Only a confirmed or checked-in reservation can be checked out")
    res.reservation_status, res.checked_out_at = "checked_out", datetime.now(timezone.utc).replace(tzinfo=None)
    # Close public registration access without discarding the owner's submission history.
    for form in res.guest_form_submissions:
        form.token_revoked = True
    sync_turnover(db, res)
    log_audit_event(db, org_id, "reservation", res.id, "checked_out", "Host", {})
    db.commit()
    return res


def guest_response(guest):
    active = [r for r in guest.reservations if r.reservation_status != "cancelled"]
    today = date.today()
    past = [r.check_in_date for r in active if r.check_in_date <= today]
    upcoming = [r.check_in_date for r in active if r.check_in_date > today]
    return {"id": guest.id, "full_name": f"{guest.first_name} {guest.last_name}".strip(), "email": guest.email, "phone": guest.phone, "stays_count": len(active), "last_stay_date": max(past) if past else None, "upcoming_stay_date": min(upcoming) if upcoming else None, "total_spent": sum(r.amount_paid for r in active)}


@router.get("/guests")
def list_guests(search: str = "", limit: int = Query(default=100, ge=1, le=500), db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    query = select(Guest).where(Guest.organization_id == org_id)
    if search:
        search = "%" + search[:200] + "%"
        query = query.where(or_(Guest.first_name.ilike(search), Guest.last_name.ilike(search), Guest.email.ilike(search), Guest.phone.ilike(search)))
    return [guest_response(g) for g in db.scalars(query.order_by(Guest.first_name, Guest.last_name).limit(limit))]


def guest_detail(guest):
    return {**guest_response(guest), "notes": guest.notes, "reservations": [{"id": r.id, "property_name": r.property.name, "check_in_date": r.check_in_date, "check_out_date": r.check_out_date, "reservation_status": r.reservation_status, "total_amount": r.total_amount, "booking_reference": r.booking_reference} for r in guest.reservations]}


@router.get("/guests/{guest_id}")
def get_guest(guest_id: str, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    return guest_detail(owned(db, Guest, guest_id, org_id))


class GuestUpdate(BaseModel):
    full_name: str | None = Field(default=None, min_length=1, max_length=200, pattern=r"\S")
    email: EmailStr | None = None
    phone: str | None = Field(default=None, max_length=50)
    notes: str | None = Field(default=None, max_length=10000)


@router.patch("/guests/{guest_id}")
def update_guest(guest_id: str, req: GuestUpdate, db: Session = Depends(get_db), org_id: str = Depends(get_current_org_id)):
    guest = owned(db, Guest, guest_id, org_id)
    for name, value in req.model_dump(exclude_unset=True).items():
        if name == "full_name" and value:
            parts = value.strip().split(" ", 1)
            guest.first_name, guest.last_name = parts[0], parts[1] if len(parts) > 1 else ""
        elif name != "full_name":
            setattr(guest, name, str(value) if value is not None else None)
    db.commit()
    return guest_detail(guest)

class TaskReply(BaseModel):
    body: str = Field(min_length=1, max_length=2000, pattern=r"\S")


def conversation_task(db, host, task_id):
    if host.role == "owner":
        _require_staff_plan(db, host.organization_id)
        query = select(OperationalTask).where(
            OperationalTask.organization_id == host.organization_id,
            OperationalTask.status != "cancelled",
        )
    else:
        require_worker(host)
        query = assigned_tasks(host)
    task = db.scalar(query.where(OperationalTask.id == task_id).with_for_update(of=OperationalTask))
    if not task or not task.staff_id:
        raise HTTPException(404, "Assigned task not found")
    return task


@router.get("/tasks/{task_id}/messages")
def task_messages(task_id: str, host=Depends(get_current_host), db: Session = Depends(get_db)):
    task = conversation_task(db, host, task_id)
    rows = db.execute(select(TaskMessage, HostUser.full_name).join(
        HostUser, TaskMessage.author_id == HostUser.id
    ).where(
        TaskMessage.task_id == task.id, TaskMessage.staff_id == task.staff_id,
        HostUser.organization_id == host.organization_id,
    ).order_by(TaskMessage.created_at, TaskMessage.id))
    return [{"id": msg.id, "author_name": name, "body": msg.body,
             "mine": msg.author_id == host.id, "created_at": msg.created_at} for msg, name in rows]


@router.post("/tasks/{task_id}/messages", status_code=201)
def post_task_message(task_id: str, reply: TaskReply, host=Depends(get_current_host), db: Session = Depends(get_db)):
    task = conversation_task(db, host, task_id)
    message = TaskMessage(task_id=task.id, author_id=host.id, staff_id=task.staff_id, body=reply.body.strip())
    db.add(message)
    db.commit()
    return {"id": message.id}
