
CREATE TYPE public.membership_status AS ENUM ('active','expired','frozen','cancelled');
CREATE TYPE public.notification_type AS ENUM ('membership_expiring','low_stock','payment_due','general');
CREATE TYPE public.payment_method AS ENUM ('cash','card','transfer','other');

CREATE OR REPLACE FUNCTION public.update_updated_at_column() RETURNS trigger
  LANGUAGE plpgsql SET search_path = public AS
$$ BEGIN NEW.updated_at = now(); RETURN NEW; END; $$;

CREATE SEQUENCE public.member_code_seq START WITH 1000;
CREATE SEQUENCE public.receipt_seq START WITH 10000;

CREATE OR REPLACE FUNCTION public.set_member_code() RETURNS trigger
  LANGUAGE plpgsql SET search_path = public AS
$$ BEGIN
  IF NEW.member_code IS NULL OR NEW.member_code = '' THEN
    NEW.member_code := 'VOLT-' || nextval('public.member_code_seq');
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.set_receipt_number() RETURNS trigger
  LANGUAGE plpgsql SET search_path = public AS
$$ BEGIN
  IF NEW.receipt_number IS NULL OR NEW.receipt_number = '' THEN
    NEW.receipt_number := 'RCP-' || nextval('public.receipt_seq');
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.decrement_stock() RETURNS trigger
  LANGUAGE plpgsql SET search_path = public AS
$$ BEGIN
  UPDATE public.products SET stock = stock - NEW.quantity WHERE id = NEW.product_id;
  RETURN NEW;
END; $$;

CREATE TABLE public.trainers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name text NOT NULL, email text, phone text,
  specialty text, bio text, photo_url text,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.trainers TO anon, authenticated, service_role;

CREATE TABLE public.members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_code text NOT NULL UNIQUE,
  full_name text NOT NULL,
  email text, phone text, gender text,
  date_of_birth date, address text, photo_url text,
  emergency_contact text,
  qr_token text NOT NULL UNIQUE DEFAULT (gen_random_uuid())::text,
  trainer_id uuid REFERENCES public.trainers(id) ON DELETE SET NULL,
  notes text,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.members TO anon, authenticated, service_role;

CREATE TABLE public.membership_plans (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL, description text,
  duration_days integer NOT NULL,
  price numeric(10,2) NOT NULL,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.membership_plans TO anon, authenticated, service_role;

CREATE TABLE public.memberships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  plan_id uuid NOT NULL REFERENCES public.membership_plans(id),
  start_date date NOT NULL DEFAULT CURRENT_DATE,
  end_date date NOT NULL,
  status public.membership_status NOT NULL DEFAULT 'active',
  frozen_at timestamptz,
  frozen_days integer NOT NULL DEFAULT 0,
  price_paid numeric(10,2) NOT NULL DEFAULT 0,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.memberships TO anon, authenticated, service_role;

CREATE TABLE public.payments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  membership_id uuid REFERENCES public.memberships(id) ON DELETE SET NULL,
  amount numeric(10,2) NOT NULL,
  method public.payment_method NOT NULL DEFAULT 'cash',
  description text,
  receipt_number text UNIQUE,
  paid_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.payments TO anon, authenticated, service_role;

CREATE TABLE public.attendance (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id uuid NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  check_in timestamptz NOT NULL DEFAULT now(),
  check_out timestamptz,
  method text NOT NULL DEFAULT 'manual',
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.attendance TO anon, authenticated, service_role;

CREATE TABLE public.products (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL, category text, sku text UNIQUE, description text,
  price numeric(10,2) NOT NULL DEFAULT 0,
  cost numeric(10,2) NOT NULL DEFAULT 0,
  stock integer NOT NULL DEFAULT 0,
  low_stock_threshold integer NOT NULL DEFAULT 5,
  image_url text,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.products TO anon, authenticated, service_role;

CREATE TABLE public.product_sales (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id uuid NOT NULL REFERENCES public.products(id),
  member_id uuid REFERENCES public.members(id) ON DELETE SET NULL,
  quantity integer NOT NULL DEFAULT 1,
  unit_price numeric(10,2) NOT NULL,
  total numeric(10,2) NOT NULL,
  method public.payment_method NOT NULL DEFAULT 'cash',
  sold_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.product_sales TO anon, authenticated, service_role;

CREATE TABLE public.notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  type public.notification_type NOT NULL,
  title text NOT NULL, message text NOT NULL,
  related_id uuid,
  read boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
GRANT ALL ON public.notifications TO anon, authenticated, service_role;

GRANT USAGE, SELECT ON SEQUENCE public.member_code_seq TO anon, authenticated, service_role;
GRANT USAGE, SELECT ON SEQUENCE public.receipt_seq TO anon, authenticated, service_role;

CREATE INDEX idx_attendance_checkin ON public.attendance (check_in DESC);
CREATE INDEX idx_attendance_member ON public.attendance (member_id);
CREATE INDEX idx_members_name ON public.members (full_name);
CREATE INDEX idx_members_trainer ON public.members (trainer_id);
CREATE INDEX idx_memberships_end ON public.memberships (end_date);
CREATE INDEX idx_memberships_member ON public.memberships (member_id);
CREATE INDEX idx_notifications_read ON public.notifications (read, created_at DESC);
CREATE INDEX idx_payments_member ON public.payments (member_id);
CREATE INDEX idx_payments_paid_at ON public.payments (paid_at DESC);
CREATE INDEX idx_sales_product ON public.product_sales (product_id);
CREATE INDEX idx_sales_sold_at ON public.product_sales (sold_at DESC);

CREATE TRIGGER set_member_code_trg BEFORE INSERT ON public.members
  FOR EACH ROW EXECUTE FUNCTION public.set_member_code();
CREATE TRIGGER set_receipt_number_trg BEFORE INSERT ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.set_receipt_number();
CREATE TRIGGER decrement_stock_trg AFTER INSERT ON public.product_sales
  FOR EACH ROW EXECUTE FUNCTION public.decrement_stock();

CREATE TRIGGER update_members_updated_at BEFORE UPDATE ON public.members
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_memberships_updated_at BEFORE UPDATE ON public.memberships
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_plans_updated_at BEFORE UPDATE ON public.membership_plans
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_products_updated_at BEFORE UPDATE ON public.products
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_trainers_updated_at BEFORE UPDATE ON public.trainers
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

INSERT INTO public.membership_plans (name, description, duration_days, price, active) VALUES
  ('Monthly', 'Standard monthly membership', 30, 49.99, true),
  ('Quarterly', '3 months membership - 10% off', 90, 134.99, true),
  ('Annual', 'Full year - best value', 365, 499.99, true),
  ('Day Pass', 'Single day access', 1, 9.99, true);
