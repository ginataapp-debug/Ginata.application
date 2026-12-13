from sqlalchemy import select, update

from backend.app.models.models import Property, Reservation


def lock_property(db, organization_id, property_id):
    """Acquire the inventory lock before touching reservations, units or blocks."""
    scope = (Property.id == property_id, Property.organization_id == organization_id)
    if db.get_bind().dialect.name == "sqlite":
        # SQLite ignores FOR UPDATE. Acquire its transaction-wide writer lock.
        db.execute(update(Property).where(*scope).values(updated_at=Property.updated_at))
    return db.scalar(select(Property).where(*scope).with_for_update().execution_options(populate_existing=True))


def lock_reservation(db, organization_id, reservation_id):
    scope = (Reservation.id == reservation_id, Reservation.organization_id == organization_id)
    property_id = select(Reservation.property_id).where(*scope).scalar_subquery()
    if lock_property(db, organization_id, property_id) is None:
        return None
    return db.scalar(select(Reservation).where(*scope).with_for_update().execution_options(populate_existing=True))
