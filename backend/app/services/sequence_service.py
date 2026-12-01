from datetime import timezone, datetime
from sqlalchemy.orm import Session
from sqlalchemy import select
from backend.app.models.models import OrgSequence
import threading

# In-memory lock for SQLite concurrency
_sqlite_sequence_locks: dict[tuple[str, str, int], threading.Lock] = {}
_sqlite_locks_lock = threading.Lock()

def _get_sqlite_lock(organization_id: str, series_key: str, year: int) -> threading.Lock:
    key = (organization_id, series_key, year)
    with _sqlite_locks_lock:
        if key not in _sqlite_sequence_locks:
            _sqlite_sequence_locks[key] = threading.Lock()
        return _sqlite_sequence_locks[key]

def get_next_sequence_number(
    db: Session,
    organization_id: str,
    series_key: str
) -> str:
    """
    Concurrency-safe sequence number generator per organization, series, and year.
    Returns formatted string: GIN-{SERIES}-{YEAR}-{SEQ:04d}
    Uses database row locking for PostgreSQL, in-memory lock for SQLite.
    """
    year = datetime.now(timezone.utc).replace(tzinfo=None).year
    series_upper = series_key.upper()

    is_sqlite = db.bind.url.drivername.startswith("sqlite")
    sqlite_lock = _get_sqlite_lock(organization_id, series_upper, year) if is_sqlite else None

    if sqlite_lock:
        sqlite_lock.acquire()

    try:
        # Query with lock if dialect supports it
        if is_sqlite:
            seq_row = db.execute(
                select(OrgSequence).where(
                    OrgSequence.organization_id == organization_id,
                    OrgSequence.series_key == series_upper,
                    OrgSequence.year == year
                )
            ).scalar_one_or_none()
        else:
            seq_row = db.execute(
                select(OrgSequence).where(
                    OrgSequence.organization_id == organization_id,
                    OrgSequence.series_key == series_upper,
                    OrgSequence.year == year
                ).with_for_update()
            ).scalar_one_or_none()

        if seq_row is None:
            seq_row = OrgSequence(
                organization_id=organization_id,
                series_key=series_upper,
                year=year,
                current_val=1
            )
            db.add(seq_row)
            db.flush()
            next_val = 1
        else:
            seq_row.current_val += 1
            db.flush()
            next_val = seq_row.current_val

        return f"GIN-{series_upper}-{year}-{next_val:04d}"
    finally:
        if sqlite_lock:
            sqlite_lock.release()
