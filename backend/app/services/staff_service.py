from datetime import date

from sqlalchemy import select

from backend.app.models.models import HostUser, OperationalTask, StaffPropertyAssignment


TURNOVER_CHECKLIST = {
    "linens": "Change linens and towels",
    "rooms": "Clean rooms, bathroom and kitchen",
    "supplies": "Restock and check supplies",
    "final_check": "Inspect the property and secure access",
}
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
        return

    due_date = (
        reservation.checked_out_at.date()
        if reservation.checked_out_at else reservation.check_out_date
    )
    if task is None:
        cleaner = db.scalar(select(HostUser).join(
            StaffPropertyAssignment, StaffPropertyAssignment.staff_id == HostUser.id
        ).where(
            StaffPropertyAssignment.property_id == reservation.property_id,
            StaffPropertyAssignment.default_cleaner.is_(True),
            HostUser.organization_id == reservation.organization_id,
            HostUser.is_active.is_(True),
            HostUser.role.not_in(("owner", "viewer")),
        ))
        db.add(OperationalTask(
            organization_id=reservation.organization_id,
            property_id=reservation.property_id,
            reservation_id=reservation.id,
            title=f"Turn over {reservation.property.name}"[:255],
            kind="cleaning",
            source="checkout",
            due_date=due_date,
            staff_id=cleaner.id if cleaner else None,
            assignee=cleaner.full_name[:200] if cleaner else None,
        ))
    elif task.status != "done":
        task.due_date = due_date
        if task.status == "cancelled":
            task.status = "open"


def turnover_available(task, reservation, today: date) -> bool:
    return (
        task.source != "checkout" or reservation is None
        or reservation.reservation_status == "checked_out"
        or reservation.check_out_date <= today
    )
