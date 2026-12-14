-- Apply before the matching API. Existing events retain reference-only delivery.
ALTER TABLE public.booking_mail_events
    ADD COLUMN IF NOT EXISTS guest_form_id varchar(36)
    REFERENCES public.guest_form_submissions(id) ON DELETE SET NULL;
