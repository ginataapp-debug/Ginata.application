-- Additive schema for calendar release, direct booking and storefronts.

-- Apply explicitly before deploying code that skips database initialization.

BEGIN;

CREATE TABLE IF NOT EXISTS public.calendar_block_releases (
	property_id VARCHAR(36) NOT NULL,
	key VARCHAR(128) NOT NULL,
	block_id VARCHAR(36) NOT NULL,
	payload JSON NOT NULL,
	result JSON NOT NULL,
	created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	PRIMARY KEY (property_id, key),
	FOREIGN KEY(property_id) REFERENCES public.properties (id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS ix_calendar_block_releases_block_id ON public.calendar_block_releases (block_id);

ALTER TABLE public.calendar_block_releases ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.calendar_block_releases FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.listing_settings (
	property_id VARCHAR(36) NOT NULL,
	booking_enabled BOOLEAN DEFAULT false NOT NULL,
	storefront_published BOOLEAN DEFAULT false NOT NULL,
	PRIMARY KEY (property_id),
	FOREIGN KEY(property_id) REFERENCES public.properties (id) ON DELETE CASCADE
);

ALTER TABLE public.listing_settings ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.listing_settings FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.booking_quotes (
	id VARCHAR(36) NOT NULL,
	organization_id VARCHAR(36) NOT NULL,
	property_id VARCHAR(36) NOT NULL,
	check_in DATE NOT NULL,
	check_out DATE NOT NULL,
	guests INTEGER NOT NULL,
	currency VARCHAR(10) NOT NULL,
	nightly_rate NUMERIC(12, 2) NOT NULL,
	room_total NUMERIC(16, 2) NOT NULL,
	cleaning_fee NUMERIC(12, 2) NOT NULL,
	tax NUMERIC(16, 2) NOT NULL,
	total NUMERIC(16, 2) NOT NULL,
	created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	expires_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	PRIMARY KEY (id),
	CONSTRAINT ck_booking_quote_stay CHECK (check_out > check_in AND guests > 0),
	FOREIGN KEY(organization_id) REFERENCES public.organizations (id) ON DELETE CASCADE,
	FOREIGN KEY(property_id) REFERENCES public.properties (id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS ix_booking_quotes_expiry ON public.booking_quotes (expires_at);

CREATE INDEX IF NOT EXISTS ix_booking_quotes_property_dates ON public.booking_quotes (property_id, check_in, check_out);

ALTER TABLE public.booking_quotes ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.booking_quotes FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.booking_requests (
	id VARCHAR(36) NOT NULL,
	organization_id VARCHAR(36) NOT NULL,
	property_id VARCHAR(36) NOT NULL,
	quote_id VARCHAR(36) NOT NULL,
	reference VARCHAR(23) NOT NULL,
	idempotency_key VARCHAR(128) NOT NULL,
	name VARCHAR(100) NOT NULL,
	email VARCHAR(254) NOT NULL,
	phone VARCHAR(32) NOT NULL,
	status VARCHAR(12) NOT NULL,
	expires_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	decided_at TIMESTAMP WITHOUT TIME ZONE,
	decided_by VARCHAR(36),
	reservation_id VARCHAR(36),
	PRIMARY KEY (id),
	CONSTRAINT uq_booking_request_retry UNIQUE (property_id, idempotency_key),
	CONSTRAINT ck_booking_request_status CHECK (status IN ('pending', 'accepted', 'declined')),
	FOREIGN KEY(organization_id) REFERENCES public.organizations (id) ON DELETE CASCADE,
	FOREIGN KEY(property_id) REFERENCES public.properties (id) ON DELETE CASCADE,
	UNIQUE (quote_id),
	FOREIGN KEY(quote_id) REFERENCES public.booking_quotes (id) ON DELETE CASCADE,
	UNIQUE (reference),
	FOREIGN KEY(decided_by) REFERENCES public.host_users (id) ON DELETE SET NULL,
	UNIQUE (reservation_id),
	FOREIGN KEY(reservation_id) REFERENCES public.reservations (id) ON DELETE SET NULL
);

CREATE INDEX IF NOT EXISTS ix_booking_requests_inbox ON public.booking_requests (organization_id, status, created_at);

ALTER TABLE public.booking_requests ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.booking_requests FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.booking_mail_events (
	id VARCHAR(36) NOT NULL,
	request_id VARCHAR(36) NOT NULL,
	kind VARCHAR(24) NOT NULL,
	status VARCHAR(12) NOT NULL,
	attempts INTEGER NOT NULL,
	next_attempt_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	PRIMARY KEY (id),
	CONSTRAINT uq_booking_mail_event UNIQUE (request_id, kind),
	FOREIGN KEY(request_id) REFERENCES public.booking_requests (id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS ix_booking_mail_due ON public.booking_mail_events (status, next_attempt_at);

ALTER TABLE public.booking_mail_events ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.booking_mail_events FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.listing_collections (
	id VARCHAR(36) NOT NULL,
	organization_id VARCHAR(36) NOT NULL,
	token_digest VARCHAR(64) NOT NULL,
	created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL,
	revoked_at TIMESTAMP WITHOUT TIME ZONE,
	PRIMARY KEY (id),
	FOREIGN KEY(organization_id) REFERENCES public.organizations (id) ON DELETE CASCADE,
	UNIQUE (token_digest)
);

CREATE INDEX IF NOT EXISTS ix_listing_collections_organization_id ON public.listing_collections (organization_id);

ALTER TABLE public.listing_collections ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.listing_collections FROM PUBLIC;

CREATE TABLE IF NOT EXISTS public.listing_collection_members (
	collection_id VARCHAR(36) NOT NULL,
	property_id VARCHAR(36) NOT NULL,
	position INTEGER NOT NULL,
	PRIMARY KEY (collection_id, property_id),
	CONSTRAINT uq_listing_collection_position UNIQUE (collection_id, position),
	FOREIGN KEY(collection_id) REFERENCES public.listing_collections (id) ON DELETE CASCADE,
	FOREIGN KEY(property_id) REFERENCES public.properties (id) ON DELETE CASCADE
);

ALTER TABLE public.listing_collection_members ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.listing_collection_members FROM PUBLIC;

DO $$
DECLARE
    role_name name;
BEGIN
    FOR role_name IN SELECT rolname FROM pg_roles WHERE rolname IN ('anon', 'authenticated')
    LOOP
        EXECUTE format('REVOKE ALL ON public.calendar_block_releases, public.listing_settings, public.booking_quotes, public.booking_requests, public.booking_mail_events, public.listing_collections, public.listing_collection_members FROM %I', role_name);
    END LOOP;
END $$;

CREATE INDEX IF NOT EXISTS ix_reservations_property_nights ON public.reservations (property_id, check_in_date, check_out_date);

CREATE INDEX IF NOT EXISTS ix_external_blocks_property_nights ON public.external_calendar_blocks (property_id, start_date, end_date);

COMMIT;
