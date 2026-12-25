/**
 * Older versions put example accounts (their password is public) and invented content in the live database.
 * Closes the accounts and turns the content back into drafts, once. Nothing is deleted; `detail` says what was changed.
 */
export const RETIRE_EXAMPLES_SQL = String.raw `
CREATE TABLE IF NOT EXISTS public.one_time_changes (name TEXT PRIMARY KEY, detail JSONB NOT NULL, applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW());
DO $$ DECLARE t TEXT; ids JSONB; done JSONB := '{}'::jsonb; BEGIN
  IF EXISTS (SELECT 1 FROM public.one_time_changes WHERE name = 'retire-examples') THEN RETURN; END IF;
  WITH changed AS (UPDATE users SET deleted_at = NOW() WHERE id::text LIKE '00000000-0000-4000-8000-%' AND email LIKE '%@diaspora.tn' AND deleted_at IS NULL RETURNING id)
    SELECT COALESCE(jsonb_agg(id), '[]'::jsonb) INTO ids FROM changed;
  UPDATE refresh_tokens SET revoked_at = NOW() WHERE revoked_at IS NULL AND ids ? user_id::text;
  done := jsonb_build_object('users', ids);
  FOREACH t IN ARRAY ARRAY['projects','news','events'] LOOP
    EXECUTE format('WITH changed AS (UPDATE %I SET status = ''draft'', published = FALSE WHERE id::text LIKE ''00000000-0000-4000-8000-%%'' AND status = ''published'' RETURNING id) SELECT COALESCE(jsonb_agg(id), ''[]''::jsonb) FROM changed', t) INTO ids;
    done := done || jsonb_build_object(t, ids);
  END LOOP;
  INSERT INTO public.one_time_changes (name, detail) VALUES ('retire-examples', done);
END $$;
`;
/**
 * The only definition of the database, for production and for the embedded
 * development database. It runs at start-up, so every statement must be safe to
 * repeat and must keep existing rows.
 */
export const SCHEMA_SQL = String.raw `

DO $$ BEGIN
  CREATE TYPE membership_status AS ENUM ('draft','submitted','paymentConfirmed','pendingReview','active','rejected','expired');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE donation_frequency AS ENUM ('oneOff','monthly');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE donation_status AS ENUM ('pending','confirmed','failed','cancelled');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(255) NOT NULL UNIQUE,
  first_name VARCHAR(100) NOT NULL,
  last_name VARCHAR(100) NOT NULL,
  country VARCHAR(100) NOT NULL,
  password_hash TEXT NOT NULL,
  google_sub VARCHAR(64),
  directory_visible BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash CHAR(64) NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS memberships (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  plan VARCHAR(40) NOT NULL,
  amount_cents INTEGER NOT NULL CHECK (amount_cents >= 0),
  djerba_connection TEXT,
  motivation TEXT,
  status membership_status NOT NULL DEFAULT 'draft',
  submitted_at TIMESTAMPTZ,
  paid_at TIMESTAMPTZ,
  expires_at DATE,
  rejection_reason TEXT,
  helloasso_checkout_intent_id VARCHAR(128) UNIQUE,
  helloasso_order_id VARCHAR(128) UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS projects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title VARCHAR(200) NOT NULL,
  category VARCHAR(60) NOT NULL,
  summary TEXT NOT NULL,
  body TEXT,
  location VARCHAR(200) NOT NULL DEFAULT 'Djerba',
  progress NUMERIC(5,4) NOT NULL DEFAULT 0 CHECK (progress BETWEEN 0 AND 1),
  target_cents INTEGER,
  raised_cents INTEGER NOT NULL DEFAULT 0,
  featured BOOLEAN NOT NULL DEFAULT FALSE,
  published BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS news (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title VARCHAR(240) NOT NULL,
  excerpt TEXT NOT NULL,
  body TEXT,
  category VARCHAR(60),
  cover_image_url TEXT,
  published BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title VARCHAR(240) NOT NULL,
  summary TEXT,
  location VARCHAR(240),
  starts_at TIMESTAMPTZ,
  ends_at TIMESTAMPTZ,
  published BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS donations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  project_id UUID REFERENCES projects(id),
  donor_email VARCHAR(255),
  anonymous BOOLEAN NOT NULL DEFAULT FALSE,
  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
  frequency donation_frequency NOT NULL,
  status donation_status NOT NULL DEFAULT 'pending',
  helloasso_checkout_intent_id VARCHAR(128) UNIQUE,
  helloasso_order_id VARCHAR(128) UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS networking_profiles (
  user_id UUID PRIMARY KEY REFERENCES users(id),
  city VARCHAR(100),
  sector VARCHAR(120),
  skills TEXT[] NOT NULL DEFAULT '{}',
  visibility JSONB NOT NULL DEFAULT '{}'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS networking_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  requester_id UUID NOT NULL REFERENCES users(id),
  recipient_id UUID NOT NULL REFERENCES users(id),
  status VARCHAR(16) NOT NULL CHECK (status IN ('pending','accepted','declined')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE(requester_id, recipient_id)
);

CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  type VARCHAR(50) NOT NULL,
  title VARCHAR(240) NOT NULL,
  body TEXT,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  token VARCHAR(255) NOT NULL UNIQUE,
  platform VARCHAR(20) NOT NULL,
  preferences JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS consents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  purpose VARCHAR(64) NOT NULL,
  granted BOOLEAN NOT NULL,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS helloasso_webhook_events (
  event_id VARCHAR(128) PRIMARY KEY,
  event_type VARCHAR(80) NOT NULL,
  payload JSONB NOT NULL,
  received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  processed_at TIMESTAMPTZ,
  processing_error TEXT
);

CREATE TABLE IF NOT EXISTS data_subject_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  request_type VARCHAR(20) NOT NULL CHECK (request_type IN ('export','erasure','rectification')),
  status VARCHAR(20) NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','processing','completed','rejected')),
  requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  processed_at TIMESTAMPTZ,
  processing_note TEXT
);

-- Columns/patches for databases originally created from older migrations.
ALTER TABLE users ADD COLUMN IF NOT EXISTS google_sub VARCHAR(64);
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS djerba_connection TEXT;
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS motivation TEXT;
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS helloasso_checkout_intent_id VARCHAR(128);
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS helloasso_order_id VARCHAR(128);
ALTER TABLE donations ADD COLUMN IF NOT EXISTS helloasso_checkout_intent_id VARCHAR(128);
ALTER TABLE donations ADD COLUMN IF NOT EXISTS helloasso_order_id VARCHAR(128);

CREATE UNIQUE INDEX IF NOT EXISTS users_google_sub_idx ON users (google_sub) WHERE google_sub IS NOT NULL;
CREATE INDEX IF NOT EXISTS memberships_user_idx ON memberships(user_id, status);
CREATE INDEX IF NOT EXISTS memberships_checkout_intent_idx ON memberships(helloasso_checkout_intent_id) WHERE helloasso_checkout_intent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS donations_user_idx ON donations(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS donations_checkout_intent_idx ON donations(helloasso_checkout_intent_id) WHERE helloasso_checkout_intent_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS notifications_user_idx ON notifications(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS helloasso_webhook_pending_idx ON helloasso_webhook_events(received_at) WHERE processed_at IS NULL;
CREATE INDEX IF NOT EXISTS data_subject_requests_user_idx ON data_subject_requests(user_id, requested_at DESC);

-- Accounts: roles, sign-in, referral
ALTER TABLE users ADD COLUMN IF NOT EXISTS role VARCHAR(16) NOT NULL DEFAULT 'member';
ALTER TABLE users ADD COLUMN IF NOT EXISTS email_verified BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS apple_sub VARCHAR(128);
ALTER TABLE users ADD COLUMN IF NOT EXISTS apple_refresh_token TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS interests TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE users ADD COLUMN IF NOT EXISTS referral_code VARCHAR(12);
ALTER TABLE users ADD COLUMN IF NOT EXISTS referred_by UUID REFERENCES users(id);
ALTER TABLE users ADD COLUMN IF NOT EXISTS referred_at TIMESTAMPTZ;
ALTER TABLE users ADD COLUMN IF NOT EXISTS directory_blocked BOOLEAN NOT NULL DEFAULT FALSE;
CREATE UNIQUE INDEX IF NOT EXISTS users_apple_sub_idx ON users(apple_sub) WHERE apple_sub IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS users_referral_code_idx ON users(referral_code) WHERE referral_code IS NOT NULL;
CREATE INDEX IF NOT EXISTS users_referred_by_idx ON users(referred_by) WHERE referred_by IS NOT NULL;

CREATE TABLE IF NOT EXISTS password_resets (
  user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  code_hash CHAR(64) NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  expires_at TIMESTAMPTZ NOT NULL
);

-- Membership review
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES users(id);
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS reviewed_at TIMESTAMPTZ;
ALTER TABLE memberships ADD COLUMN IF NOT EXISTS paid_offline BOOLEAN NOT NULL DEFAULT FALSE;

-- Editorial workflow: draft, pending, published, rejected. The published column stays in step.
DO $$ DECLARE t TEXT; BEGIN
  FOREACH t IN ARRAY ARRAY['news','projects','events'] LOOP
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = t AND column_name = 'status') THEN
      EXECUTE format('ALTER TABLE %I ADD COLUMN status VARCHAR(12) NOT NULL DEFAULT ''draft''', t);
      EXECUTE format('UPDATE %I SET status = ''published'' WHERE published', t);
    END IF;
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS author_id UUID REFERENCES users(id)', t);
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS reviewed_by UUID REFERENCES users(id)', t);
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS review_note TEXT', t);
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now()', t);
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS published_at TIMESTAMPTZ', t);
    EXECUTE format('ALTER TABLE %I ADD COLUMN IF NOT EXISTS cover_image_url TEXT', t);
    EXECUTE format('UPDATE %I SET published_at = created_at WHERE published AND published_at IS NULL', t);
  END LOOP;
END $$;
ALTER TABLE news ADD COLUMN IF NOT EXISTS project_id UUID REFERENCES projects(id) ON DELETE SET NULL;
ALTER TABLE projects ADD COLUMN IF NOT EXISTS stage VARCHAR(12) NOT NULL DEFAULT 'ongoing';
ALTER TABLE projects ADD COLUMN IF NOT EXISTS milestones JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE projects ADD COLUMN IF NOT EXISTS beneficiaries TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE events ADD COLUMN IF NOT EXISTS body TEXT;
ALTER TABLE events ADD COLUMN IF NOT EXISTS registration_open BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE IF NOT EXISTS event_registrations (
  event_id UUID NOT NULL REFERENCES events(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (event_id, user_id)
);

CREATE TABLE IF NOT EXISTS media (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id UUID REFERENCES users(id),
  content_type VARCHAR(40) NOT NULL,
  bytes BYTEA NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  topic VARCHAR(24) NOT NULL,
  name VARCHAR(200) NOT NULL,
  email VARCHAR(255) NOT NULL,
  body TEXT NOT NULL,
  handled_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS profile_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reported_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reason TEXT NOT NULL,
  resolved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS user_blocks (
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  PRIMARY KEY (user_id, blocked_id)
);

ALTER TABLE notifications ADD COLUMN IF NOT EXISTS link VARCHAR(200);
`;
