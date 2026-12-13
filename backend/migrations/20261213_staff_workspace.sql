BEGIN;

ALTER TABLE public.operational_tasks ADD COLUMN IF NOT EXISTS staff_id varchar(36);
ALTER TABLE public.operational_tasks ADD COLUMN IF NOT EXISTS checklist json;

CREATE TABLE IF NOT EXISTS public.staff_property_assignments (
    property_id varchar(36) REFERENCES public.properties (id) ON DELETE CASCADE,
    staff_id varchar(36) REFERENCES public.host_users (id) ON DELETE CASCADE,
    default_cleaner boolean NOT NULL DEFAULT false,
    PRIMARY KEY (property_id, staff_id)
);

CREATE TABLE IF NOT EXISTS public.staff_task_alerts (
    id varchar(36) PRIMARY KEY,
    task_id varchar(36) NOT NULL REFERENCES public.operational_tasks (id) ON DELETE CASCADE,
    staff_id varchar(36) NOT NULL REFERENCES public.host_users (id) ON DELETE CASCADE,
    status varchar(20) NOT NULL,
    attempts integer NOT NULL,
    next_attempt_at timestamp without time zone NOT NULL,
    created_at timestamp without time zone NOT NULL
);

CREATE TABLE IF NOT EXISTS public.staff_task_messages (
    id varchar(36) PRIMARY KEY,
    task_id varchar(36) NOT NULL REFERENCES public.operational_tasks (id) ON DELETE CASCADE,
    staff_id varchar(36) NOT NULL REFERENCES public.host_users (id) ON DELETE CASCADE,
    author_id varchar(36) NOT NULL REFERENCES public.host_users (id) ON DELETE CASCADE,
    body varchar(2000) NOT NULL,
    created_at timestamp without time zone NOT NULL
);

-- An older draft used a different conversation table. Stop on a mismatched
-- existing table so a maintainer can reconcile its messages explicitly.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'staff_task_messages'
          AND column_name = 'staff_id' AND is_nullable = 'NO'
    ) THEN
        RAISE EXCEPTION 'Existing staff_task_messages needs assignment reconciliation';
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS ix_staff_task_alerts_task_id ON public.staff_task_alerts (task_id);
CREATE INDEX IF NOT EXISTS ix_staff_task_alerts_next_attempt_at ON public.staff_task_alerts (next_attempt_at);
CREATE INDEX IF NOT EXISTS ix_staff_task_messages_task_id ON public.staff_task_messages (task_id);

ALTER TABLE public.staff_property_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_task_alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_task_messages ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.staff_property_assignments, public.staff_task_alerts, public.staff_task_messages
    FROM PUBLIC, anon, authenticated;

COMMIT;
