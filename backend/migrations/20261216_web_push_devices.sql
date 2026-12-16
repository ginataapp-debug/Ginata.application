-- Browser endpoints stay private and expire with their host session.
CREATE TABLE public.web_push_devices (
  id varchar(64) PRIMARY KEY,
  session_id varchar(36) NOT NULL REFERENCES public.host_sessions(id) ON DELETE CASCADE,
  subscription text NOT NULL,
  delivered_at timestamp without time zone NOT NULL,
  retry_at timestamp without time zone NOT NULL,
  tested_at timestamp without time zone,
  failures integer NOT NULL DEFAULT 0
);
CREATE INDEX ix_web_push_devices_session ON public.web_push_devices(session_id);
ALTER TABLE public.web_push_devices ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.web_push_devices FROM PUBLIC, anon, authenticated;
