\set ON_ERROR_STOP on
INSERT INTO public.membership_payments
  (user_id, plan, amount_kes, reference, status)
VALUES
  ('00000000-0000-0000-0000-000000000004', 'plus', 299, 'renewal-concurrent-a', 'pending'),
  ('00000000-0000-0000-0000-000000000004', 'vip', 499, 'renewal-concurrent-b', 'pending');
