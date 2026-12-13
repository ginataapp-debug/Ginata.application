from datetime import datetime, timedelta, timezone
import logging

from sqlalchemy import select, update

from backend.app.core.config import settings
from backend.app.models.models import HostUser, OperationalTask, Organization, StaffPropertyAssignment, StaffTaskAlert
from backend.app.services.email_service import send_email


logger = logging.getLogger("uvicorn.error")


def utc_now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def queue_assignment_alert(db, task) -> None:
    db.flush()
    db.execute(update(StaffTaskAlert).where(
        StaffTaskAlert.task_id == task.id, StaffTaskAlert.status == "pending",
    ).values(status="skipped"))
    if task.staff_id:
        db.add(StaffTaskAlert(task_id=task.id, staff_id=task.staff_id, next_attempt_at=utc_now()))


def assignment_alert_statuses(db, tasks: list[dict]) -> dict[str, str]:
    assignees = {task["id"]: task["staff_id"] for task in tasks if task["staff_id"]}
    if not assignees:
        return {}
    rows = db.scalars(select(StaffTaskAlert).where(
        StaffTaskAlert.task_id.in_(assignees),
    ).order_by(StaffTaskAlert.created_at.desc(), StaffTaskAlert.id.desc()))
    result = {}
    for alert in rows:
        if assignees[alert.task_id] == alert.staff_id:
            result.setdefault(alert.task_id, alert.status)
    return result


def deliver_staff_alerts(session_factory, *, limit: int = 10) -> None:
    """Try due alerts through the configured transport, committing each outcome."""
    for _ in range(limit):
        with session_factory.begin() as db:
            now = utc_now()
            alert = db.scalar(select(StaffTaskAlert).where(
                StaffTaskAlert.status == "pending", StaffTaskAlert.next_attempt_at <= now,
            ).order_by(StaffTaskAlert.next_attempt_at, StaffTaskAlert.id).limit(1).with_for_update(skip_locked=True))
            if alert is None:
                return
            recipient = db.scalar(select(HostUser.email).join(
                OperationalTask, OperationalTask.staff_id == HostUser.id,
            ).join(
                Organization, Organization.id == OperationalTask.organization_id,
            ).join(
                StaffPropertyAssignment,
                (StaffPropertyAssignment.property_id == OperationalTask.property_id)
                & (StaffPropertyAssignment.staff_id == HostUser.id),
            ).where(
                OperationalTask.id == alert.task_id,
                HostUser.id == alert.staff_id,
                HostUser.organization_id == OperationalTask.organization_id,
                HostUser.is_active.is_(True),
                HostUser.role.not_in(("owner", "viewer")),
                Organization.is_active.is_(True),
                OperationalTask.status.in_(("open", "in_progress")),
            ))
            if not recipient:
                alert.status = "skipped"
                continue
            alert.attempts += 1
            try:
                sent = send_email(
                    recipient, "Work assigned in Ginata", "New property task",
                    "<p>A property task is assigned to you. Sign in to view the task and its due date.</p>",
                    action_url=f"{settings.APP_URL.rstrip('/')}/app/",
                    action_label="Open My work today",
                    plain_text="A property task is assigned to you. Sign in to Ginata to view the task and its due date.",
                )
            except Exception:
                sent = False
                logger.warning("Staff assignment email transport raised an error.")
            if sent:
                alert.status = "sent"
            elif alert.attempts >= 4:
                alert.status = "failed"
            else:
                alert.next_attempt_at = now + timedelta(minutes=2 ** alert.attempts)
