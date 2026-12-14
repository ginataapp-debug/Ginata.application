import uuid
from datetime import datetime, date, timezone
from decimal import Decimal
from sqlalchemy import (
    Column, String, Integer, Numeric, Boolean, Date, DateTime, Text, ForeignKey, JSON, Index, UniqueConstraint, false
)
from sqlalchemy.orm import relationship
from backend.app.core.database import Base

def utc_timestamp() -> datetime:
    """UTC without tzinfo for the existing timestamp-without-time-zone columns."""
    return datetime.now(timezone.utc).replace(tzinfo=None)


def generate_uuid() -> str:
    return str(uuid.uuid4())

class Organization(Base):
    __tablename__ = "organizations"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    name = Column(String(255), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    tax_id = Column(String(100), nullable=True)  # e.g., KRA PIN
    phone = Column(String(50), nullable=True)
    email = Column(String(255), nullable=True)
    address = Column(String(255), nullable=True)
    city = Column(String(100), nullable=True)
    country = Column(String(100), default="Kenya", nullable=False)
    logo_url = Column(String(500), nullable=True)
    owner_name = Column(String(200), nullable=True)
    description = Column(Text, nullable=True)
    payment_details = Column(Text, nullable=True)
    document_preferences = Column(JSON, nullable=True)
    brand_color = Column(String(20), default="#003329", nullable=True)
    avatar_initials = Column(String(10), nullable=True)
    is_active = Column(Boolean, default=True, nullable=False, server_default="1")
    suspended_at = Column(DateTime, nullable=True)
    suspended_reason = Column(Text, nullable=True)
    trial_used = Column(Boolean, default=False, nullable=False, server_default="0")
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    properties = relationship("Property", back_populates="organization", cascade="all, delete-orphan")
    reservations = relationship("Reservation", back_populates="organization", cascade="all, delete-orphan")
    invoices = relationship("Invoice", back_populates="organization", cascade="all, delete-orphan")
    payments = relationship("Payment", back_populates="organization", cascade="all, delete-orphan")
    document_templates = relationship("DocumentTemplate", back_populates="organization", cascade="all, delete-orphan")
    host_users = relationship("HostUser", back_populates="organization", cascade="all, delete-orphan")


class HostUser(Base):
    __tablename__ = "host_users"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    email = Column(String(255), unique=True, nullable=False, index=True)
    password_hash = Column(String(255), nullable=False)
    salt = Column(String(100), nullable=False)
    full_name = Column(String(200), nullable=False)
    phone = Column(String(50), nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)
    is_verified = Column(Boolean, default=False, nullable=False)
    session_token = Column(String(255), nullable=True, index=True)
    last_login_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    supabase_user_id = Column(String(36), unique=True, nullable=True)
    google_email = Column(String(255), nullable=True)
    avatar_url = Column(String(500), nullable=True)
    reset_code_hash = Column(String(255), nullable=True)
    reset_code_salt = Column(String(100), nullable=True)
    reset_expires_at = Column(DateTime, nullable=True)
    reset_attempts = Column(Integer, default=0, nullable=False, server_default="0")
    is_super_admin = Column(Boolean, default=False, nullable=False, server_default="0")
    admin_role = Column(String(50), nullable=True)
    role = Column(String(50), default="owner", nullable=False, server_default="owner")
    permissions = Column(JSON, nullable=True)
    mfa_enabled = Column(Boolean, default=False, nullable=False, server_default="0")
    mfa_secret = Column(String(128), nullable=True)
    theme_preference = Column(String(20), default="system", nullable=False, server_default="system")

    @property
    def has_password(self):
        return bool(self.password_hash)

    @property
    def google_linked(self):
        return bool(self.supabase_user_id)

    organization = relationship("Organization", back_populates="host_users")


class Subscription(Base):
    __tablename__ = "subscriptions"

    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), primary_key=True)
    plan = Column(String(30), nullable=False)
    status = Column(String(30), nullable=False, default="active")
    billing_cycle = Column(String(20), nullable=True)  # monthly, annual
    trial_started_at = Column(DateTime, nullable=True)
    trial_ends_at = Column(DateTime, nullable=True)
    trial_revoked_at = Column(DateTime, nullable=True)
    current_period_end = Column(DateTime, nullable=True)
    grace_period_ends_at = Column(DateTime, nullable=True)
    auto_renew = Column(Boolean, default=False, nullable=False, server_default="0")
    note = Column(Text, nullable=True)
    created_at = Column(DateTime, nullable=False, default=utc_timestamp)


class OperationalTask(Base):
    __tablename__ = "operational_tasks"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="SET NULL"), nullable=True)
    kind = Column(String(30), nullable=False, default="other")
    title = Column(String(255), nullable=False)
    notes = Column(Text, nullable=True)
    priority = Column(String(20), nullable=False, default="normal")
    status = Column(String(20), nullable=False, default="open")
    due_date = Column(Date, nullable=True)
    assignee = Column(String(200), nullable=True)
    staff_id = Column(String(36), nullable=True)
    checklist = Column(JSON, nullable=True)
    completed_at = Column(DateTime, nullable=True)
    source = Column(String(20), nullable=False, default="manual")
    created_at = Column(DateTime, nullable=False, default=utc_timestamp)


class TaskMessage(Base):
    __tablename__ = "staff_task_messages"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    task_id = Column(String(36), ForeignKey("operational_tasks.id", ondelete="CASCADE"), nullable=False, index=True)
    staff_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False)
    author_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False)
    body = Column(String(2000), nullable=False)
    created_at = Column(DateTime, nullable=False, default=utc_timestamp)


class StaffTaskAlert(Base):
    __tablename__ = "staff_task_alerts"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    task_id = Column(String(36), ForeignKey("operational_tasks.id", ondelete="CASCADE"), nullable=False, index=True)
    staff_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False)
    status = Column(String(20), nullable=False, default="pending")
    attempts = Column(Integer, nullable=False, default=0)
    next_attempt_at = Column(DateTime, nullable=False, index=True)
    created_at = Column(DateTime, nullable=False, default=utc_timestamp)


class StaffPropertyAssignment(Base):
    __tablename__ = "staff_property_assignments"

    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), primary_key=True)
    staff_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), primary_key=True)
    default_cleaner = Column(Boolean, nullable=False, default=False)


class ExternalCalendarBlock(Base):
    __tablename__ = "external_calendar_blocks"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False, index=True)
    source = Column(String(30), nullable=False)
    uid = Column(String(500), nullable=False)
    start_date = Column(Date, nullable=False)
    end_date = Column(Date, nullable=False)
    summary = Column(String(255), nullable=True)

    __table_args__ = (UniqueConstraint("property_id", "source", "uid", name="uq_external_event"),)


class HostSession(Base):
    __tablename__ = "host_sessions"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False, index=True)
    token_hash = Column(String(64), unique=True, nullable=False, index=True)
    expires_at = Column(DateTime, nullable=False, index=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)


class HostEmailVerification(Base):
    __tablename__ = "host_email_verifications"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False, index=True)
    email = Column(String(255), nullable=False)
    code_hash = Column(String(255), nullable=False)
    expires_at = Column(DateTime, nullable=False, index=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    consumed_at = Column(DateTime, nullable=True)
    attempts = Column(Integer, default=0, nullable=False)


class GoogleOAuthState(Base):
    __tablename__ = "google_oauth_states"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False, index=True)
    nonce_hash = Column(String(64), unique=True, nullable=False, index=True)
    expires_at = Column(DateTime, nullable=False, index=True)
    consumed_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)


class GoogleOAuthCredential(Base):
    __tablename__ = "google_oauth_credentials"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), unique=True, nullable=False, index=True)
    provider_account_id = Column(String(255), unique=True, nullable=False)
    email = Column(String(255), nullable=False)
    encrypted_refresh_token = Column(Text, nullable=False)
    scopes = Column(JSON, nullable=False, default=list)
    last_refreshed_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class Property(Base):
    __tablename__ = "properties"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    name = Column(String(255), nullable=False)
    slug = Column(String(255), nullable=False)
    address = Column(String(255), nullable=True)
    city = Column(String(100), nullable=True)
    country = Column(String(100), default="Kenya", nullable=False)
    default_nightly_rate = Column(Numeric(12, 2), default=Decimal("15000.00"), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    cleaning_fee = Column(Numeric(12, 2), default=Decimal("3500.00"), nullable=False)
    tax_rate = Column(Numeric(5, 4), default=Decimal("0.0000"), nullable=False)  # 0% default (VAT removed)
    image_url = Column(String(500), nullable=True)
    property_type = Column(String(50), default="villa", nullable=False, server_default="villa")
    status = Column(String(30), default="active", nullable=False, server_default="active")

    description = Column(Text, nullable=True)
    house_rules = Column(Text, nullable=True)
    amenities = Column(JSON, nullable=True, default=list)
    gallery_urls = Column(JSON, nullable=True, default=list)
    bedrooms = Column(Integer, nullable=True)
    bathrooms = Column(Integer, nullable=True)
    max_guests = Column(Integer, nullable=True)

    @property
    def ical_feed_url(self):
        from backend.app.core.config import settings
        return f"{settings.PUBLIC_API_BASE_URL}/api/v1/properties/{self.id}/feed.ics?token={self.ical_feed_token}"

    # Multi-channel Calendar Sync URLs (iCal feeds)
    airbnb_ical_url = Column(String(500), nullable=True)
    booking_com_ical_url = Column(String(500), nullable=True)
    ical_feed_token = Column(String(100), default=generate_uuid, nullable=False)
    last_synced_at = Column(DateTime, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    organization = relationship("Organization", back_populates="properties")
    units = relationship("PropertyUnit", back_populates="property", cascade="all, delete-orphan")
    reservations = relationship("Reservation", back_populates="property", cascade="all, delete-orphan")
    expenses = relationship("Expense", back_populates="property", cascade="all, delete-orphan")
    inventory_items = relationship("PropertyInventoryItem", back_populates="property", cascade="all, delete-orphan")

    __table_args__ = (
        UniqueConstraint("organization_id", "slug", name="uq_org_property_slug"),
    )


class PropertyUnit(Base):
    __tablename__ = "property_units"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False, index=True)
    name = Column(String(255), nullable=False)
    max_guests = Column(Integer, default=4, nullable=False)
    bedrooms = Column(Integer, default=1, nullable=False)
    bathrooms = Column(Integer, default=1, nullable=False)
    is_generated = Column(Boolean, default=False, server_default=false(), nullable=False)
    status = Column(String(50), default="active", nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)

    property = relationship("Property", back_populates="units")
    reservations = relationship("Reservation", back_populates="unit")


class Guest(Base):
    __tablename__ = "guests"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    first_name = Column(String(100), nullable=False)
    last_name = Column(String(100), nullable=False)
    email = Column(String(255), nullable=True, index=True)
    phone = Column(String(50), nullable=True, index=True)
    id_type = Column(String(50), nullable=True)  # passport, national_id, driving_license
    notes = Column(Text, nullable=True)
    id_number_masked = Column(String(100), nullable=True)
    nationality = Column(String(100), nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    reservations = relationship("Reservation", back_populates="primary_guest")


class Reservation(Base):
    __tablename__ = "reservations"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False, index=True)
    unit_id = Column(String(36), ForeignKey("property_units.id", ondelete="SET NULL"), nullable=True, index=True)
    primary_guest_id = Column(String(36), ForeignKey("guests.id", ondelete="RESTRICT"), nullable=False, index=True)

    booking_reference = Column(String(100), nullable=True)
    booking_source = Column(String(50), default="direct", nullable=False)  # direct, phone, walk_in, airbnb, booking_com, other
    reservation_status = Column(String(50), default="confirmed", nullable=False)  # draft, confirmed, checked_in, checked_out, cancelled
    payment_status = Column(String(50), default="unpaid", nullable=False)  # unpaid, partial, paid, refunded
    guest_info_status = Column(String(50), default="pending", nullable=False)  # pending, completed, needs_review

    check_in_date = Column(Date, nullable=False, index=True)
    check_out_date = Column(Date, nullable=False, index=True)
    checked_in_at = Column(DateTime, nullable=True)
    checked_out_at = Column(DateTime, nullable=True)
    check_in_time = Column(String(10), default="15:00", nullable=False)
    check_out_time = Column(String(10), default="11:00", nullable=False)
    number_of_guests = Column(Integer, default=1, nullable=False)
    number_of_nights = Column(Integer, default=1, nullable=False)

    nightly_rate = Column(Numeric(12, 2), nullable=False)
    base_amount = Column(Numeric(12, 2), nullable=False)
    cleaning_fee = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    service_fee = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    discount_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    tax_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    total_amount = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)

    amount_paid = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    balance_due = Column(Numeric(12, 2), nullable=False)

    # Agent Referral / Commission Tracking
    has_agent = Column(Boolean, default=False, nullable=False)
    agent_name = Column(String(200), nullable=True)
    agent_phone = Column(String(50), nullable=True)
    agent_commission_percent = Column(Numeric(5, 2), default=Decimal("0.00"), nullable=False)
    agent_commission_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    net_host_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)

    internal_notes = Column(Text, nullable=True)
    special_requests = Column(Text, nullable=True)

    has_conflict = Column(Boolean, default=False, nullable=False)
    conflict_override_reason = Column(Text, nullable=True)
    conflict_overridden_by = Column(String(100), nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    organization = relationship("Organization", back_populates="reservations")
    property = relationship("Property", back_populates="reservations")
    unit = relationship("PropertyUnit", back_populates="reservations")
    primary_guest = relationship("Guest", back_populates="reservations")
    additional_guests = relationship("ReservationGuest", back_populates="reservation", cascade="all, delete-orphan")
    guest_form_submissions = relationship("GuestFormSubmission", back_populates="reservation", cascade="all, delete-orphan")
    invoices = relationship("Invoice", back_populates="reservation", cascade="all, delete-orphan")
    payments = relationship("Payment", back_populates="reservation", cascade="all, delete-orphan")
    generated_documents = relationship("GeneratedDocument", back_populates="reservation", cascade="all, delete-orphan")

    __table_args__ = (
        Index("ix_res_org_dates", "organization_id", "property_id", "check_in_date", "check_out_date"),
    )


class ReservationGuest(Base):
    __tablename__ = "reservation_guests"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="CASCADE"), nullable=False, index=True)
    name = Column(String(200), nullable=False)
    email = Column(String(255), nullable=True)
    phone = Column(String(50), nullable=True)
    is_primary = Column(Boolean, default=False, nullable=False)
    age_category = Column(String(20), default="adult", nullable=False)  # adult, child, infant

    reservation = relationship("Reservation", back_populates="additional_guests")


class GuestForm(Base):
    __tablename__ = "guest_forms"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="SET NULL"), nullable=True)
    mode = Column(String(50), default="ginata_hosted", nullable=False)  # ginata_hosted, google_forms
    title = Column(String(255), nullable=False)
    description = Column(Text, nullable=True)
    is_active = Column(Boolean, default=True, nullable=False)
    fields_config = Column(JSON, nullable=True)

    # Google forms specific fields
    google_form_id = Column(String(255), nullable=True)
    google_sheet_id = Column(String(255), nullable=True)
    google_connected_email = Column(String(255), nullable=True)
    google_sync_status = Column(String(50), default="disconnected", nullable=False)  # connected, syncing, failed, disconnected
    google_last_sync_at = Column(DateTime, nullable=True)
    google_last_error = Column(Text, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class GuestFormSubmission(Base):
    __tablename__ = "guest_form_submissions"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="CASCADE"), nullable=False, index=True)
    token = Column(String(100), unique=True, nullable=False, index=True)
    token_expires_at = Column(DateTime, nullable=False)
    token_revoked = Column(Boolean, default=False, nullable=False)
    form_status = Column(String(50), default="unopened", nullable=False)  # unopened, opened, submitted, completed, needs_review

    submitted_at = Column(DateTime, nullable=True)
    guest_name = Column(String(200), nullable=True)
    guest_email = Column(String(255), nullable=True)
    guest_phone = Column(String(50), nullable=True)
    eta = Column(String(50), nullable=True)
    flight_number = Column(String(50), nullable=True)
    transport_mode = Column(String(50), nullable=True)
    dietary_requirements = Column(Text, nullable=True)
    special_requests = Column(Text, nullable=True)
    id_type = Column(String(50), nullable=True)
    id_number = Column(String(100), nullable=True)
    id_photo_url = Column(String(500), nullable=True)
    companion_details = Column(JSON, nullable=True)
    raw_data = Column(JSON, nullable=True)

    review_notes = Column(Text, nullable=True)
    reviewed_by = Column(String(100), nullable=True)
    reviewed_at = Column(DateTime, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    reservation = relationship("Reservation", back_populates="guest_form_submissions")


class GoogleFormSyncState(Base):
    __tablename__ = "google_form_sync_states"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    guest_form_id = Column(String(36), ForeignKey("guest_forms.id", ondelete="CASCADE"), unique=True, nullable=False)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False, index=True)
    google_form_id = Column(String(255), nullable=False, index=True)
    responder_uri = Column(String(500), nullable=True)
    question_map = Column(JSON, nullable=True)
    last_response_time = Column(String(64), nullable=True)
    watch_id = Column(String(255), nullable=True, index=True)
    watch_expires_at = Column(DateTime, nullable=True)
    consecutive_failures = Column(Integer, default=0, nullable=False)
    next_attempt_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class GoogleFormResponse(Base):
    __tablename__ = "google_form_responses"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="CASCADE"), nullable=False, index=True)
    guest_form_id = Column(String(36), ForeignKey("guest_forms.id", ondelete="CASCADE"), nullable=False, index=True)
    google_form_id = Column(String(255), nullable=False)
    google_response_id = Column(String(255), nullable=False)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="SET NULL"), nullable=True, index=True)
    submission_id = Column(String(36), ForeignKey("guest_form_submissions.id", ondelete="SET NULL"), nullable=True)
    match_status = Column(String(30), default="unmatched", nullable=False)  # matched, unmatched
    sync_status = Column(String(30), default="processing", nullable=False)  # processing, synced, pending_review, failed
    match_reason = Column(String(255), nullable=True)
    guest_name = Column(String(200), nullable=True)
    guest_email = Column(String(255), nullable=True)
    guest_phone = Column(String(50), nullable=True)
    booking_reference = Column(String(100), nullable=True)
    check_in_date = Column(Date, nullable=True)
    answers = Column(JSON, nullable=True)
    submitted_at = Column(DateTime, nullable=True)
    attempts = Column(Integer, default=0, nullable=False)
    last_error = Column(Text, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    __table_args__ = (
        UniqueConstraint("google_form_id", "google_response_id", name="uq_google_form_response"),
    )


class HostNotification(Base):
    __tablename__ = "host_notifications"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    kind = Column(String(50), nullable=False)
    title = Column(String(255), nullable=False)
    body = Column(Text, nullable=True)
    entity_type = Column(String(50), nullable=True)
    entity_id = Column(String(36), nullable=True)
    dedupe_key = Column(String(255), unique=True, nullable=True)
    read_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False, index=True)


class Invoice(Base):
    __tablename__ = "invoices"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="CASCADE"), nullable=False, index=True)
    invoice_number = Column(String(100), nullable=False)  # unique per org
    document_type = Column(String(50), default="invoice", nullable=False)  # invoice, pro_forma, quotation
    status = Column(String(50), default="draft", nullable=False)  # draft, issued, paid, partially_paid, cancelled, amended

    issue_date = Column(Date, default=date.today, nullable=False)
    due_date = Column(Date, nullable=False)
    currency = Column(String(10), default="KES", nullable=False)

    # Supplier details snapshot
    supplier_name = Column(String(255), nullable=False)
    supplier_tax_pin = Column(String(100), nullable=True)
    supplier_address = Column(String(255), nullable=True)
    supplier_email = Column(String(255), nullable=True)
    supplier_phone = Column(String(50), nullable=True)
    supplier_logo_url = Column(String(500), nullable=True)

    # Guest / Primary billing contact
    billing_name = Column(String(200), nullable=False)
    billing_email = Column(String(255), nullable=True)
    billing_phone = Column(String(50), nullable=True)

    # Optional Company details (without altering guest personal identity)
    billing_company_name = Column(String(255), nullable=True)
    billing_company_pin = Column(String(100), nullable=True)
    billing_company_address = Column(String(255), nullable=True)

    subtotal = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    discount_total = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    tax_total = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    grand_total = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    amount_paid = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    balance_due = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)

    payment_terms = Column(Text, nullable=True)
    payment_instructions = Column(Text, nullable=True)  # M-Pesa, Bank details
    notes = Column(Text, nullable=True)
    footer = Column(Text, nullable=True)

    version = Column(Integer, default=1, nullable=False)
    issued_at = Column(DateTime, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    organization = relationship("Organization", back_populates="invoices")
    reservation = relationship("Reservation", back_populates="invoices")
    line_items = relationship("InvoiceLineItem", back_populates="invoice", cascade="all, delete-orphan", order_by="InvoiceLineItem.position")
    payment_allocations = relationship("PaymentAllocation", back_populates="invoice", cascade="all, delete-orphan")
    credit_notes = relationship("CreditNote", back_populates="invoice", cascade="all, delete-orphan")

    __table_args__ = (
        UniqueConstraint("organization_id", "invoice_number", name="uq_org_invoice_num"),
    )


class InvoiceLineItem(Base):
    __tablename__ = "invoice_line_items"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    invoice_id = Column(String(36), ForeignKey("invoices.id", ondelete="CASCADE"), nullable=False, index=True)
    position = Column(Integer, default=0, nullable=False)
    description = Column(String(255), nullable=False)
    quantity = Column(Numeric(10, 2), default=Decimal("1.00"), nullable=False)
    unit_price = Column(Numeric(12, 2), nullable=False)
    tax_rate = Column(Numeric(5, 4), default=Decimal("0.00"), nullable=False)
    tax_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    discount_amount = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    total_amount = Column(Numeric(12, 2), nullable=False)

    invoice = relationship("Invoice", back_populates="line_items")


class Payment(Base):
    __tablename__ = "payments"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="CASCADE"), nullable=False, index=True)
    invoice_id = Column(String(36), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True, index=True)

    amount = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    payment_method = Column(String(50), default="mpesa", nullable=False)  # mpesa, card, bank_transfer, cash, other
    transaction_reference = Column(String(100), nullable=True)  # M-Pesa receipt or transaction code
    is_verified = Column(Boolean, default=False, nullable=False)  # distinguish manually recorded vs verified
    verification_source = Column(String(50), default="manual", nullable=False)  # manual, mpesa_c2b, stripe
    payment_date = Column(DateTime, default=utc_timestamp, nullable=False)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)

    organization = relationship("Organization", back_populates="payments")
    reservation = relationship("Reservation", back_populates="payments")
    allocations = relationship("PaymentAllocation", back_populates="payment", cascade="all, delete-orphan")
    receipt = relationship("Receipt", back_populates="payment", uselist=False, cascade="all, delete-orphan")


class PaymentAllocation(Base):
    __tablename__ = "payment_allocations"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    payment_id = Column(String(36), ForeignKey("payments.id", ondelete="CASCADE"), nullable=False, index=True)
    invoice_id = Column(String(36), ForeignKey("invoices.id", ondelete="CASCADE"), nullable=False, index=True)
    allocated_amount = Column(Numeric(12, 2), nullable=False)

    payment = relationship("Payment", back_populates="allocations")
    invoice = relationship("Invoice", back_populates="payment_allocations")


class Receipt(Base):
    __tablename__ = "receipts"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    payment_id = Column(String(36), ForeignKey("payments.id", ondelete="CASCADE"), nullable=False, unique=True)
    receipt_number = Column(String(100), nullable=False)
    receipt_date = Column(Date, default=date.today, nullable=False)
    amount_received = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    payment_method = Column(String(50), nullable=False)
    transaction_reference = Column(String(100), nullable=True)
    remaining_balance = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    issued_to_name = Column(String(200), nullable=False)
    issued_by_name = Column(String(200), nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)

    payment = relationship("Payment", back_populates="receipt")

    __table_args__ = (
        UniqueConstraint("organization_id", "receipt_number", name="uq_org_receipt_num"),
    )


class CreditNote(Base):
    __tablename__ = "credit_notes"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    invoice_id = Column(String(36), ForeignKey("invoices.id", ondelete="CASCADE"), nullable=False, index=True)
    credit_note_number = Column(String(100), nullable=False)
    reason = Column(Text, nullable=False)
    amount = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    issued_at = Column(DateTime, default=utc_timestamp, nullable=False)

    invoice = relationship("Invoice", back_populates="credit_notes")

    __table_args__ = (
        UniqueConstraint("organization_id", "credit_note_number", name="uq_org_credit_note_num"),
    )


class DocumentTemplate(Base):
    __tablename__ = "document_templates"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=True)
    name = Column(String(255), default="Standard Forest Estate", nullable=False)
    layout_style = Column(String(50), default="minimalist_luxury", nullable=False)  # minimalist_luxury, classic_monograph, modern_corporate
    primary_color = Column(String(20), default="#003329", nullable=False)  # Forest Green
    secondary_color = Column(String(20), default="#466557", nullable=False)  # Sage
    font_family = Column(String(50), default="Plus Jakarta Sans", nullable=False)
    logo_url = Column(String(500), nullable=True)
    header_text = Column(Text, nullable=True)
    footer_text = Column(Text, nullable=True)
    payment_instructions = Column(Text, nullable=True)
    tax_notes = Column(Text, nullable=True)
    is_default = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    organization = relationship("Organization", back_populates="document_templates")


class GeneratedDocument(Base):
    __tablename__ = "generated_documents"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="CASCADE"), nullable=False, index=True)
    invoice_id = Column(String(36), ForeignKey("invoices.id", ondelete="SET NULL"), nullable=True)
    receipt_id = Column(String(36), ForeignKey("receipts.id", ondelete="SET NULL"), nullable=True)
    document_type = Column(String(50), nullable=False)  # invoice, pro_forma, receipt, credit_note, quotation
    file_format = Column(String(10), nullable=False)  # pdf, docx, csv
    file_path = Column(String(500), nullable=False)
    file_name = Column(String(255), nullable=False)
    file_size = Column(Integer, default=0, nullable=False)
    version = Column(Integer, default=1, nullable=False)
    secure_token = Column(String(100), unique=True, nullable=False, index=True)
    token_expires_at = Column(DateTime, nullable=False)
    is_revoked = Column(Boolean, default=False, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)

    reservation = relationship("Reservation", back_populates="generated_documents")
    delivery_attempts = relationship("DocumentDeliveryAttempt", back_populates="document", cascade="all, delete-orphan")


class DocumentDeliveryAttempt(Base):
    __tablename__ = "document_delivery_attempts"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    document_id = Column(String(36), ForeignKey("generated_documents.id", ondelete="CASCADE"), nullable=False, index=True)
    channel = Column(String(50), nullable=False)  # email, whatsapp, secure_link
    recipient = Column(String(255), nullable=False)
    status = Column(String(50), default="draft", nullable=False)  # draft, queued, sent, delivered, failed
    error_message = Column(Text, nullable=True)
    attempted_at = Column(DateTime, default=utc_timestamp, nullable=False)
    delivered_at = Column(DateTime, nullable=True)

    document = relationship("GeneratedDocument", back_populates="delivery_attempts")


class AuditLog(Base):
    __tablename__ = "audit_logs"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    entity_type = Column(String(50), nullable=False)  # reservation, payment, invoice, receipt, guest_form
    entity_id = Column(String(36), nullable=False)
    action = Column(String(100), nullable=False)  # created, confirmed, overridden_conflict, payment_recorded, issued, etc.
    actor_name = Column(String(100), default="Host", nullable=False)
    details = Column(JSON, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)


class OrgSequence(Base):
    __tablename__ = "org_sequences"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False)
    series_key = Column(String(50), nullable=False)  # invoice, receipt, credit_note
    year = Column(Integer, nullable=False)
    current_val = Column(Integer, default=0, nullable=False)

    __table_args__ = (
        UniqueConstraint("organization_id", "series_key", "year", name="uq_org_series_year"),
    )


class Expense(Base):
    __tablename__ = "expenses"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False, index=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="SET NULL"), nullable=True)

    title = Column(String(255), nullable=False)
    category = Column(String(100), default="maintenance", nullable=False)  # maintenance, utilities, cleaning, supplies, repair, management, staff, other
    amount = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    expense_date = Column(Date, default=date.today, nullable=False)
    vendor_name = Column(String(200), nullable=True)
    receipt_reference = Column(String(100), nullable=True)
    payment_method = Column(String(50), default="mpesa", nullable=False)  # mpesa, bank_wire, cash, card
    attachment_url = Column(String(500), nullable=True)
    notes = Column(Text, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    property = relationship("Property", back_populates="expenses")


class PropertyInventoryItem(Base):
    __tablename__ = "property_inventory_items"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="CASCADE"), nullable=False, index=True)

    name = Column(String(255), nullable=False)
    category = Column(String(100), default="linen", nullable=False)  # linen, electronics, kitchenware, furniture, toiletries, security, keys, other
    quantity = Column(Integer, default=1, nullable=False)
    condition = Column(String(50), default="good", nullable=False)  # new, good, fair, needs_replacement, damaged
    room_location = Column(String(100), nullable=True)  # Master Bedroom, Kitchen, Living Room, etc.
    replacement_cost_kes = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    last_inspected_at = Column(DateTime, default=utc_timestamp, nullable=False)
    notes = Column(Text, nullable=True)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    property = relationship("Property", back_populates="inventory_items")


class MessageThread(Base):
    __tablename__ = "message_threads"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    property_id = Column(String(36), ForeignKey("properties.id", ondelete="SET NULL"), nullable=True)
    reservation_id = Column(String(36), ForeignKey("reservations.id", ondelete="SET NULL"), nullable=True)

    channel = Column(String(50), default="whatsapp", nullable=False)  # whatsapp, airbnb, booking_com, sms, internal
    participant_name = Column(String(200), nullable=False)
    participant_contact = Column(String(200), nullable=True)  # phone or email or external ID
    status = Column(String(50), default="active", nullable=False)  # active, archived
    last_message_at = Column(DateTime, default=utc_timestamp, nullable=False)

    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)

    messages = relationship("Message", back_populates="thread", cascade="all, delete-orphan", order_by="Message.created_at.asc()")


class Message(Base):
    __tablename__ = "messages"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    thread_id = Column(String(36), ForeignKey("message_threads.id", ondelete="CASCADE"), nullable=False, index=True)
    sender_type = Column(String(50), default="host", nullable=False)  # host, guest, agent, system
    sender_name = Column(String(200), nullable=False)
    content = Column(Text, nullable=False)
    is_read = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)

    thread = relationship("MessageThread", back_populates="messages")


class MessageTemplate(Base):
    """Pre-built, reusable guest messages a host can copy & paste into Airbnb,
    Booking.com, WhatsApp, SMS or email. Scoped per organization so it follows
    the host across devices."""
    __tablename__ = "message_templates"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    title = Column(String(255), nullable=False)
    category = Column(String(50), default="general", nullable=False)  # airbnb, booking_com, whatsapp, sms, email, general
    body = Column(Text, nullable=False)
    variables = Column(JSON, nullable=True)  # list of {{placeholder}} keys used in body
    is_active = Column(Boolean, default=True, nullable=False)
    use_count = Column(Integer, default=0, nullable=False)  # times copied by the host
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class SubscriptionPlanConfig(Base):
    """Super Admin configurable subscription plans and entitlements."""
    __tablename__ = "subscription_plans"

    id = Column(String(30), primary_key=True)  # starter, pro, premium
    name = Column(String(100), nullable=False)
    description = Column(Text, nullable=True)
    monthly_price_kes = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    annual_price_kes = Column(Numeric(12, 2), default=Decimal("0.00"), nullable=False)
    max_properties = Column(Integer, nullable=True)  # null = unlimited
    storage_limit_mb = Column(Integer, default=100, nullable=False)
    features = Column(JSON, nullable=False, default=dict)
    is_available = Column(Boolean, default=True, nullable=False)
    sort_order = Column(Integer, default=0, nullable=False)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class SubscriptionPayment(Base):
    """Commercial M-Pesa Daraja subscription payment ledger (separate from guest booking payments)."""
    __tablename__ = "subscription_payments"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    host_id = Column(String(36), ForeignKey("host_users.id", ondelete="SET NULL"), nullable=True, index=True)
    plan = Column(String(30), nullable=False)  # pro, premium
    billing_period = Column(String(20), nullable=False)  # monthly, annual
    amount = Column(Numeric(12, 2), nullable=False)
    currency = Column(String(10), default="KES", nullable=False)
    phone_number = Column(String(30), nullable=False)
    provider = Column(String(30), default="mpesa_daraja", nullable=False)
    merchant_request_id = Column(String(100), nullable=True, index=True)
    checkout_request_id = Column(String(100), unique=True, nullable=True, index=True)
    mpesa_receipt_number = Column(String(100), unique=True, nullable=True, index=True)
    submitted_receipt_reference = Column(String(100), nullable=True)
    transaction_date = Column(DateTime, nullable=True)
    status = Column(String(30), default="pending", nullable=False, index=True)  # pending, successful, failed, cancelled, expired, under_review
    callback_status = Column(String(30), default="pending", nullable=False)  # pending, processed, duplicate_ignored, invalid, manual_verified
    subscription_activated = Column(Boolean, default=False, nullable=False)
    activation_status = Column(String(30), default="pending", nullable=False)  # pending, activated, rejected, not_applicable
    failure_reason = Column(Text, nullable=True)
    raw_stk_response = Column(JSON, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False, index=True)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class PaymentCallbackLog(Base):
    """Raw Daraja callback log for idempotency, reconciliation, and security auditing."""
    __tablename__ = "payment_callback_logs"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    subscription_payment_id = Column(String(36), ForeignKey("subscription_payments.id", ondelete="SET NULL"), nullable=True, index=True)
    checkout_request_id = Column(String(100), nullable=True, index=True)
    merchant_request_id = Column(String(100), nullable=True)
    result_code = Column(Integer, nullable=True)
    result_desc = Column(Text, nullable=True)
    mpesa_receipt_number = Column(String(100), nullable=True)
    amount = Column(Numeric(12, 2), nullable=True)
    payload = Column(JSON, nullable=False)
    processing_status = Column(String(30), nullable=False)  # processed, duplicate, rejected, unmatched
    received_at = Column(DateTime, default=utc_timestamp, nullable=False)


class ManualPaymentVerification(Base):
    """Records every Super Admin manual payment verification decision."""
    __tablename__ = "manual_payment_verifications"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    subscription_payment_id = Column(String(36), ForeignKey("subscription_payments.id", ondelete="CASCADE"), nullable=False, index=True)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    reviewer_host_id = Column(String(36), ForeignKey("host_users.id", ondelete="SET NULL"), nullable=True)
    reviewer_email = Column(String(255), nullable=False)
    transaction_reference = Column(String(100), nullable=False)
    amount = Column(Numeric(12, 2), nullable=False)
    decision = Column(String(30), nullable=False)  # approved, rejected, needs_info
    reason = Column(Text, nullable=False)
    verified_at = Column(DateTime, default=utc_timestamp, nullable=False)


class StaffInvite(Base):
    """Organization staff invitations with role and granular permissions."""
    __tablename__ = "staff_invites"

    id = Column(String(36), primary_key=True, default=generate_uuid)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    invited_by_host_id = Column(String(36), ForeignKey("host_users.id", ondelete="SET NULL"), nullable=True)
    email = Column(String(255), nullable=False, index=True)
    full_name = Column(String(200), nullable=False)
    role = Column(String(50), default="staff", nullable=False)
    permissions = Column(JSON, nullable=False, default=list)
    token_hash = Column(String(64), unique=True, nullable=False, index=True)
    status = Column(String(30), default="pending", nullable=False)  # pending, accepted, revoked, expired
    expires_at = Column(DateTime, nullable=False)
    accepted_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)


class SystemSetting(Base):
    """Platform-wide configurable settings managed by Super Admin."""
    __tablename__ = "system_settings"

    key = Column(String(100), primary_key=True)
    value = Column(JSON, nullable=False)
    description = Column(Text, nullable=True)
    updated_by = Column(String(255), nullable=True)
    updated_at = Column(DateTime, default=utc_timestamp, onupdate=utc_timestamp, nullable=False)


class StorageAsset(Base):
    """Tracks ownership, size, and visibility of uploaded media assets."""
    __tablename__ = "storage_assets"

    key = Column(String(128), primary_key=True)
    organization_id = Column(String(36), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True)
    asset_kind = Column(String(30), default="property_image", nullable=False)
    size_bytes = Column(Integer, default=0, nullable=False)
    is_public = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime, default=utc_timestamp, nullable=False)
