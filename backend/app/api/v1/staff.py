from datetime import date, datetime, time, timedelta, timezone
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import or_, select
from sqlalchemy.orm import Session, aliased

from backend.app.api.deps import get_current_host, get_current_owner
from backend.app.api.v1.organization import _require_staff_plan
from backend.app.core.database import get_db
from backend.app.models.models import HostUser, OperationalTask, Property, Reservation, StaffPropertyAssignment
from backend.app.services.staff_alert_service import assignment_alert_statuses, queue_assignment_alert
from backend.app.services.staff_service import TURNOVER_CHECKLIST, operations_now, scheduled_time, sync_turnover, turnover_available

router = APIRouter(prefix="/team", tags=["Team workspace"])


class PropertyTeam(BaseModel):
    staff_ids: list[str] = Field(max_length=100)
    default_cleaner_id: str | None = None


class TaskAssignment(BaseModel):
    staff_id: str | None = None


class WorkUpdate(BaseModel):
    status: Literal["in_progress", "done"] | None = None
    checklist: list[str] | None = Field(default=None, max_length=len(TURNOVER_CHECKLIST))
    check_item: str | None = None
    checked: bool | None = None


class IssueReport(BaseModel):
    title: str = Field(min_length=1, max_length=150, pattern=r"\S")
    notes: str | None = Field(default=None, max_length=2000)


def active_staff(db, owner):
    return db.scalars(select(HostUser).where(
        HostUser.organization_id == owner.organization_id,
        HostUser.is_active.is_(True),
        HostUser.role != "owner",
    ).order_by(HostUser.full_name)).all()


def work_rows():
    arrival = aliased(Reservation)
    candidate = aliased(Reservation)
    next_arrival_id = select(candidate.id).where(
        candidate.organization_id == Reservation.organization_id,
        candidate.property_id == Reservation.property_id,
        or_(Reservation.unit_id.is_(None), candidate.unit_id == Reservation.unit_id),
        candidate.id != Reservation.id,
        candidate.reservation_status.in_(("confirmed", "checked_in")),
        candidate.check_in_date >= OperationalTask.due_date,
    ).order_by(candidate.check_in_date, candidate.check_in_time, candidate.id).limit(1).correlate(
        Reservation, OperationalTask,
    ).scalar_subquery()
    return select(
        OperationalTask, Property.name, Reservation, arrival.check_in_date, arrival.check_in_time,
    ).join(Property, Property.id == OperationalTask.property_id).outerjoin(
        Reservation, Reservation.id == OperationalTask.reservation_id,
    ).outerjoin(arrival, arrival.id == next_arrival_id)


def task_data(task, property_name, reservation, arrival_date, arrival_time, *, now):
    today = now.date()
    available = turnover_available(task, reservation, now)
    same_day_arrival = task.due_date is not None and task.due_date == arrival_date == today
    missed_arrival = same_day_arrival and now.time() >= scheduled_time(arrival_time, time(15))
    overdue = task.status not in ("done", "cancelled") and (
        missed_arrival or (task.due_date is not None and task.due_date < today)
    )
    blocked_reason = None
    if not available:
        if reservation.reservation_status == "checked_in":
            blocked_reason = "Waiting for the host to record checkout"
        else:
            scheduled = scheduled_time(reservation.check_out_time, time(11))
            blocked_reason = f"Opens at checkout · {scheduled:%H:%M} EAT"

    return {
        "id": task.id,
        "property_id": task.property_id,
        "property_name": property_name,
        "title": task.title,
        "notes": task.notes,
        "kind": task.kind,
        "next_arrival_date": arrival_date,
        "next_arrival_time": arrival_time,
        "status": task.status,
        "due_date": task.due_date,
        "staff_id": task.staff_id,
        "overdue": overdue,
        "available": available,
        "blocked_reason": blocked_reason,
        "checklist": TURNOVER_CHECKLIST if task.source == "checkout" else {},
        "checked": task.checklist or [],
    }


@router.get("/operations")
def team_operations(owner: HostUser = Depends(get_current_owner), db: Session = Depends(get_db)):
    _require_staff_plan(db, owner.organization_id)
    members = active_staff(db, owner)
    staff_ids = {m.id for m in members}
    properties = db.scalars(select(Property).where(
        Property.organization_id == owner.organization_id
    ).order_by(Property.name)).all()
    assignments = {}
    for assignment in db.scalars(select(StaffPropertyAssignment).join(Property).where(
        Property.organization_id == owner.organization_id,
        StaffPropertyAssignment.staff_id.in_(staff_ids),
    )):
        assignments.setdefault(assignment.property_id, []).append(assignment)

    now = operations_now()
    rows = db.execute(work_rows().where(
        OperationalTask.organization_id == owner.organization_id,
        Property.organization_id == owner.organization_id,
        OperationalTask.status != "cancelled",
        or_(OperationalTask.status != "done", OperationalTask.source == "checkout"),
    ).order_by(OperationalTask.due_date.desc(), OperationalTask.created_at.desc()))
    tasks, ready, pending_turnover, needs_attention = [], set(), set(), set()
    for row in rows:
        task = row[0]
        item = task_data(*row, now=now)
        if item["staff_id"] not in staff_ids:
            item["staff_id"] = None
        if task.status != "done":
            tasks.append(item)
            if task.kind == "maintenance" or item["overdue"]:
                needs_attention.add(task.property_id)
        if task.source == "checkout" and task.due_date and task.due_date <= now.date():
            (ready if task.status == "done" else pending_turnover).add(task.property_id)
    result = []
    for prop in properties:
        team = assignments.get(prop.id, [])
        readiness = "no_turnover"
        if prop.id in needs_attention:
            readiness = "needs_attention"
        elif prop.id in pending_turnover:
            readiness = "turnover_pending"
        elif prop.id in ready:
            readiness = "ready"
        result.append({
            "id": prop.id,
            "name": prop.name,
            "staff_ids": [a.staff_id for a in team],
            "default_cleaner_id": next((a.staff_id for a in team if a.default_cleaner), None),
            "readiness": readiness,
        })
    alerts = assignment_alert_statuses(db, tasks)
    for task in tasks:
        task["assignment_alert"] = alerts.get(task["id"])
    return {
        "members": [{"id": member.id, "name": member.full_name, "role": member.role} for member in members],
        "properties": result,
        "tasks": sorted(tasks, key=lambda item: item["due_date"] or date.max),
    }


@router.post("/turnovers/backfill")
def backfill_turnovers(owner: HostUser = Depends(get_current_owner), db: Session = Depends(get_db)):
    _require_staff_plan(db, owner.organization_id)
    today = operations_now().date()
    has_turnover = select(OperationalTask.id).where(
        OperationalTask.reservation_id == Reservation.id,
        OperationalTask.organization_id == owner.organization_id,
        OperationalTask.source == "checkout",
    ).exists()
    stays = db.scalars(select(Reservation).where(
        Reservation.organization_id == owner.organization_id,
        Reservation.reservation_status.in_(("confirmed", "checked_in")),
        Reservation.check_out_date.between(today, today + timedelta(days=90)),
        ~has_turnover,
    ).order_by(Reservation.check_out_date, Reservation.id).limit(100).with_for_update()).all()
    created = sum(sync_turnover(db, stay) for stay in stays)
    db.commit()
    return {"created": created}


@router.put("/properties/{property_id}")
def set_property_team(property_id: str, request: PropertyTeam, owner: HostUser = Depends(get_current_owner), db: Session = Depends(get_db)):
    _require_staff_plan(db, owner.organization_id)
    prop = db.scalar(select(Property).where(
        Property.id == property_id, Property.organization_id == owner.organization_id
    ).with_for_update())
    if not prop:
        raise HTTPException(404, "Property not found")
    members = {member.id: member for member in active_staff(db, owner)}
    selected = set(request.staff_ids)
    cleaner = members.get(request.default_cleaner_id)
    if not selected <= members.keys():
        raise HTTPException(422, "Choose active staff from your organisation.")
    if request.default_cleaner_id and (
        cleaner is None or cleaner.id not in selected or cleaner.role == "viewer"
    ):
        raise HTTPException(422, "Choose a cleaner who can work on this property.")

    previous = db.scalars(select(StaffPropertyAssignment).where(
        StaffPropertyAssignment.property_id == prop.id,
    )).all()
    previous_ids = {a.staff_id for a in previous}
    for assignment in previous:
        if assignment.staff_id in selected:
            assignment.default_cleaner = assignment.staff_id == request.default_cleaner_id
        else:
            db.delete(assignment)
    for staff_id in selected - previous_ids:
        db.add(StaffPropertyAssignment(
            property_id=prop.id, staff_id=staff_id,
            default_cleaner=staff_id == request.default_cleaner_id,
        ))
    tasks = db.scalars(select(OperationalTask).where(
        OperationalTask.organization_id == owner.organization_id,
        OperationalTask.property_id == prop.id,
        OperationalTask.status.in_(("open", "in_progress")),
    ).with_for_update())
    for task in tasks:
        previous_staff = task.staff_id
        if task.staff_id and task.staff_id not in selected:
            task.staff_id = task.assignee = None
        if cleaner and not task.staff_id and task.status == "open" and task.source == "checkout":
            task.staff_id, task.assignee = cleaner.id, cleaner.full_name[:200]
        if previous_staff != task.staff_id:
            queue_assignment_alert(db, task)
    db.commit()
    return {"saved": True}


@router.patch("/tasks/{task_id}/assignment")
def assign_task(task_id: str, request: TaskAssignment, owner: HostUser = Depends(get_current_owner), db: Session = Depends(get_db)):
    _require_staff_plan(db, owner.organization_id)
    task = db.scalar(select(OperationalTask).where(
        OperationalTask.id == task_id, OperationalTask.organization_id == owner.organization_id
    ).with_for_update())
    if not task or not task.property_id:
        raise HTTPException(404, "Property task not found")
    if task.status in ("done", "cancelled"):
        raise HTTPException(409, "This task is closed.")
    member = None
    if request.staff_id is not None:
        member = db.scalar(select(HostUser).join(
            StaffPropertyAssignment, StaffPropertyAssignment.staff_id == HostUser.id
        ).where(
            StaffPropertyAssignment.property_id == task.property_id,
            HostUser.id == request.staff_id, HostUser.organization_id == owner.organization_id,
            HostUser.is_active.is_(True), HostUser.role.not_in(("owner", "viewer")),
        ))
        if not member:
            raise HTTPException(422, "Choose active staff assigned to this property.")
    previous_staff = task.staff_id
    task.staff_id = member.id if member else None
    task.assignee = member.full_name[:200] if member else None
    if previous_staff != task.staff_id:
        queue_assignment_alert(db, task)
    db.commit()
    return {"saved": True}


def staff_properties(host):
    return select(Property).join(StaffPropertyAssignment).where(
        Property.organization_id == host.organization_id, StaffPropertyAssignment.staff_id == host.id,
    )


def assigned_tasks(host):
    return work_rows().join(
        StaffPropertyAssignment, StaffPropertyAssignment.property_id == Property.id,
    ).where(
        OperationalTask.organization_id == host.organization_id,
        Property.organization_id == host.organization_id,
        StaffPropertyAssignment.staff_id == host.id,
        OperationalTask.staff_id == host.id,
        OperationalTask.status != "cancelled",
    )


def require_worker(host):
    if (host.role or "owner").lower() in ("owner", "viewer"):
        raise HTTPException(403, "This account cannot change staff work.")


@router.get("/my-work")
def my_work(host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    now = operations_now()
    rows = db.execute(assigned_tasks(host).order_by(OperationalTask.due_date, OperationalTask.created_at))
    return {
        "date": now.date(),
        "can_work": (host.role or "owner").lower() not in ("owner", "viewer"),
        "properties": [{"id": p.id, "name": p.name} for p in db.scalars(staff_properties(host).order_by(Property.name))],
        "tasks": [task_data(*row, now=now) for row in rows],
    }


@router.patch("/my-work/{task_id}")
def update_work(task_id: str, update: WorkUpdate, host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    require_worker(host)
    row = db.execute(assigned_tasks(host).where(OperationalTask.id == task_id).with_for_update(of=OperationalTask)).one_or_none()
    if not row:
        raise HTTPException(404, "Assigned task not found")
    task, _, reservation, _, _ = row
    now = operations_now()
    if task.status == "done":
        if update.status == "done":
            return task_data(*row, now=now)
        raise HTTPException(409, "This task is already done.")
    if not turnover_available(task, reservation, now):
        raise HTTPException(409, "This turnover opens at scheduled checkout or when the host records checkout. Checked-in stays require recorded checkout.")
    if update.check_item is not None or update.checked is not None:
        if (
            task.source != "checkout" or update.check_item not in TURNOVER_CHECKLIST
            or update.checked is None or update.checklist is not None
        ):
            raise HTTPException(422, "Update one valid checklist item and its checked state.")
        checked = set(task.checklist or [])
        if update.checked:
            checked.add(update.check_item)
        else:
            checked.discard(update.check_item)
        task.checklist = [item for item in TURNOVER_CHECKLIST if item in checked]
    elif update.checklist is not None:
        if task.source != "checkout" or not set(update.checklist) <= TURNOVER_CHECKLIST.keys():
            raise HTTPException(422, "Choose items from this task's checklist.")
        task.checklist = list(dict.fromkeys(update.checklist))
    if update.status == "done":
        if task.source == "checkout" and set(task.checklist or []) != TURNOVER_CHECKLIST.keys():
            raise HTTPException(409, "Finish the turnover checklist first.")
        task.completed_at = datetime.now(timezone.utc).replace(tzinfo=None)
    if update.status:
        task.status = update.status
    db.commit()
    return task_data(*row, now=now)


@router.post("/my-properties/{property_id}/issues", status_code=201)
def report_issue(property_id: str, issue: IssueReport, host: HostUser = Depends(get_current_host), db: Session = Depends(get_db)):
    require_worker(host)
    prop = db.scalar(staff_properties(host).where(Property.id == property_id))
    if not prop:
        raise HTTPException(404, "Assigned property not found")
    task = OperationalTask(
        organization_id=host.organization_id, property_id=prop.id,
        title=issue.title.strip(), notes=issue.notes, due_date=operations_now().date(),
        kind="maintenance", source="staff_report",
    )
    db.add(task)
    db.commit()
    return {"id": task.id}
