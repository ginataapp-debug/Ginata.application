ALTER TABLE public.property_units
    ADD COLUMN IF NOT EXISTS is_generated boolean NOT NULL DEFAULT false;
