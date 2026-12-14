from sqlalchemy import Boolean, CheckConstraint, Column, Date, DateTime, ForeignKey, Index
from sqlalchemy import Integer, JSON, Numeric, String, UniqueConstraint, false

from backend.app.core.database import Base
from backend.app.models.models import generate_uuid, utc_timestamp


class CalendarBlockRelease(Base):
    __tablename__ = "calendar_block_releases"

    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), primary_key=True)
    key = Column(String(128), primary_key=True)
    block_id = Column(String(36), nullable=False, index=True)
    payload = Column(JSON, nullable=False)
    result = Column(JSON, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)


class ListingSettings(Base):
    __tablename__ = "listing_settings"

    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), primary_key=True)
    booking_enabled = Column(Boolean, nullable=False, default=False, server_default=false())
    storefront_published = Column(Boolean, nullable=False, default=False, server_default=false())


class BookingQuote(Base):
    __tablename__ = "booking_quotes"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False)
    check_in = Column(Date, nullable=False)
    check_out = Column(Date, nullable=False)
    guests = Column(Integer, nullable=False)
    currency = Column(String(10), nullable=False)
    nightly_rate = Column(Numeric(12, 2), nullable=False)
    room_total = Column(Numeric(16, 2), nullable=False)
    cleaning_fee = Column(Numeric(12, 2), nullable=False)
    tax = Column(Numeric(16, 2), nullable=False)
    total = Column(Numeric(16, 2), nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    expires_at = Column(DateTime, nullable=False)

    __table_args__ = (
        CheckConstraint("check_out > check_in AND guests > 0", name="ck_booking_quote_stay"),
        Index("ix_booking_quotes_property_dates", "property_id", "check_in", "check_out"),
        Index("ix_booking_quotes_expiry", "expires_at"),
    )


class BookingRequest(Base):
    __tablename__ = "booking_requests"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False)
    quote_id = Column(String(36), ForeignKey("booking_quotes.id", ondelete="CASCADE"), nullable=False, unique=True)
    reference = Column(String(23), nullable=False, unique=True)
    idempotency_key = Column(String(128), nullable=False)
    name = Column(String(100), nullable=False)
    email = Column(String(254), nullable=False)
    phone = Column(String(32), nullable=False)
    status = Column(String(12), nullable=False)
    expires_at = Column(DateTime, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    decided_at = Column(DateTime)
    decided_by = Column(String(36), ForeignKey("host_users.id", ondelete="SET NULL"))
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="SET NULL"), unique=True)

    __table_args__ = (
        UniqueConstraint("property_id", "idempotency_key", name="uq_booking_request_retry"),
        CheckConstraint("status IN ('pending', 'accepted', 'declined')", name="ck_booking_request_status"),
        Index("ix_booking_requests_inbox", "organization_id", "status", "created_at"),
    )


class BookingMailEvent(Base):
    __tablename__ = "booking_mail_events"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    request_id = Column(String(36), ForeignKey("booking_requests.id", ondelete="CASCADE"), nullable=False)
    kind = Column(String(24), nullable=False)
    guest_form_id = Column(String(36), ForeignKey("guest_form_submissions.id", ondelete="SET NULL"))
    status = Column(String(12), default="queued", nullable=False)
    attempts = Column(Integer, default=0, nullable=False)
    next_attempt_at = Column(DateTime, default=utc_timestamp, nullable=False)

    __table_args__ = (
        UniqueConstraint("request_id", "kind", name="uq_booking_mail_event"),
        Index("ix_booking_mail_due", "status", "next_attempt_at"),
    )


class ListingCollection(Base):
    __tablename__ = "listing_collections"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    token_digest = Column(String(64), nullable=False, unique=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    revoked_at = Column(DateTime)


class ListingCollectionMember(Base):
    __tablename__ = "listing_collection_members"

    collection_id = Column(String(36), ForeignKey("listing_collections.id", ondelete="CASCADE"), primary_key=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), primary_key=True)
    position = Column(Integer, nullable=False)

    __table_args__ = (UniqueConstraint("collection_id", "position", name="uq_listing_collection_position"),)
