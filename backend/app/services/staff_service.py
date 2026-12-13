from datetime import datetime, time, timezone
from zoneinfo import ZoneInfo

from sqlalchemy import delete, select, update

from backend.app.models.models import HostUser, OperationalTask, Property, StaffPropertyAssignment


from backend.app.services.staff_alert_service import queue_assignment_alert


TURNOVER_CHECKLIST = {
    "linens": "Change linens and towels",
    "rooms": "Clean rooms, bathroom and kitchen",
    "supplies": "Restock and check supplies",
    "final_check": "Inspect the property and secure access",
}
OPERATIONS_TIME_ZONE = ZoneInfo("Africa/Nairobi")
ACTIVE_RESERVATIONS = ("confirmed", "checked_in", "checked_out")


def sync_turnover(db, reservation):
    """Call in the same transaction as the booking change, holding its row lock."""
    task = db.scalars(select(OperationalTask).where(
        OperationalTask.reservation_id == reservation.id,
        OperationalTask.organization_id == reservation.organization_id,
        OperationalTask.source == "checkout",
    ).order_by(OperationalTask.created_at).with_for_update()).first()

    if reservation.reservation_status not in ACTIVE_RESERVATIONS:
        if task and task.status != "done":
            task.status = "cancelled"
        return False

    due_date = reservation.check_out_date
    if reservation.checked_out_at:
        actual_checkout = reservation.checked_out_at.replace(tzinfo=timezone.utc).astimezone(OPERATIONS_TIME_ZONE)
        due_date = min(due_date, actual_checkout.date())
    if task is None:
        db.scalar(select(Property.id).where(Property.id == reservation.property_id).with_for_update())
        cleaner = db.scalar(select(HostUser).join(
            StaffPropertyAssignment, StaffPropertyAssignment.staff_id == HostUser.id
        ).where(
            StaffPropertyAssignment.property_id == reservation.property_id,
            StaffPropertyAssignment.default_cleaner.is_(True),
            HostUser.organization_id == reservation.organization_id,
            HostUser.is_active.is_(True),
            HostUser.role.not_in(("owner", "viewer")),
        ).with_for_update(of=HostUser))
        task = OperationalTask(
            organization_id=reservation.organization_id,
            property_id=reservation.property_id,
            reservation_id=reservation.id,
            title=f"Turn over {reservation.property.name}"[:255],
            kind="cleaning",
            source="checkout",
            due_date=due_date,
            staff_id=cleaner.id if cleaner else None,
            assignee=cleaner.full_name[:200] if cleaner else None,
        )
        db.add(task)
        if cleaner:
            queue_assignment_alert(db, task)
        return True
    elif task.status != "done":
        task.due_date = due_date
        if task.status == "cancelled":
            task.status = "open"
            if task.staff_id:
                queue_assignment_alert(db, task)
    return False


def release_staff_work(db, member, *, remove_properties: bool) -> None:
    assignments = (
        delete(StaffPropertyAssignment) if remove_properties else
        update(StaffPropertyAssignment).values(default_cleaner=False)
    )
    db.execute(assignments.where(StaffPropertyAssignment.staff_id == member.id))
    db.execute(update(OperationalTask).where(
        OperationalTask.organization_id == member.organization_id,
        OperationalTask.staff_id == member.id,
        OperationalTask.status.in_(("open", "in_progress")),
    ).values(staff_id=None, assignee=None))


def operations_now() -> datetime:
    return datetime.now(OPERATIONS_TIME_ZONE)


def scheduled_time(value: str | None, fallback: time) -> time:
    try:
        return time.fromisoformat(value).replace(tzinfo=None) if value else fallback
    except ValueError:
        return fallback


def turnover_available(task, reservation, now: datetime) -> bool:
    if task.source != "checkout" or reservation is None or reservation.reservation_status == "checked_out":
        return True
    if reservation.reservation_status == "checked_in":
        return False
    checkout = datetime.combine(
        reservation.check_out_date,
        scheduled_time(reservation.check_out_time, time(11)),
        tzinfo=now.tzinfo,
    )
    return now >= checkout
