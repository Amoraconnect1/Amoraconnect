\set ON_ERROR_STOP on
CREATE TABLE public.member_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  status text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX member_reports_admin_queue_idx
  ON public.member_reports(status, created_at DESC);
CREATE INDEX member_reports_status_created_idx
  ON public.member_reports(status, created_at DESC);
