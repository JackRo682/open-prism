CREATE TABLE "conversations" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"title" text NOT NULL,
	"model" text NOT NULL,
	"created_at" bigint NOT NULL,
	"updated_at" bigint NOT NULL
);

CREATE INDEX "conversations_owner" ON "conversations" ("user_id","updated_at");
CREATE TABLE "files" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"name" text NOT NULL,
	"key" text NOT NULL,
	"size" bigint NOT NULL,
	"type" text NOT NULL,
	"created_at" bigint NOT NULL
);

CREATE INDEX "files_owner" ON "files" ("user_id");
CREATE TABLE "messages" (
	"id" text PRIMARY KEY NOT NULL,
	"conversation_id" text NOT NULL,
	"role" text NOT NULL,
	"content" text NOT NULL,
	"model" text,
	"created_at" bigint NOT NULL,
	FOREIGN KEY ("conversation_id") REFERENCES "conversations"("id") ON UPDATE no action ON DELETE cascade
);

CREATE INDEX "messages_conversation" ON "messages" ("conversation_id","created_at");
CREATE TABLE "rate_limits" (
	"key" text PRIMARY KEY NOT NULL,
	"count" bigint NOT NULL,
	"expires_at" bigint NOT NULL
);

CREATE TABLE "usage" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"model" text NOT NULL,
	"provider" text NOT NULL,
	"input_tokens" bigint DEFAULT 0 NOT NULL,
	"output_tokens" bigint DEFAULT 0 NOT NULL,
	"status" text NOT NULL,
	"error" text,
	"duration" bigint DEFAULT 0 NOT NULL,
	"created_at" bigint NOT NULL
);

CREATE INDEX "usage_owner" ON "usage" ("user_id","created_at");
CREATE TABLE "account_flags" (
	"user_id" text PRIMARY KEY NOT NULL,
	"reason" text NOT NULL,
	"created_at" bigint NOT NULL
);

CREATE TABLE "billing_config" (
	"key" text PRIMARY KEY NOT NULL,
	"value" text NOT NULL,
	"updated_at" bigint NOT NULL
);

CREATE TABLE "payments" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"amount" bigint NOT NULL,
	"mode" text NOT NULL,
	"status" text NOT NULL,
	"payment_key" text,
	"created_at" bigint NOT NULL
);

CREATE UNIQUE INDEX "payments_payment_key_unique" ON "payments" ("payment_key");
CREATE INDEX "payments_owner" ON "payments" ("user_id","created_at");
CREATE TABLE "wallet_events" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"mode" text NOT NULL,
	"kind" text NOT NULL,
	"amount" bigint NOT NULL,
	"reference" text NOT NULL,
	"created_at" bigint NOT NULL
);

CREATE UNIQUE INDEX "wallet_events_reference_unique" ON "wallet_events" ("reference");
CREATE INDEX "wallet_owner" ON "wallet_events" ("user_id","mode","created_at");
ALTER TABLE "usage" ADD "rate_snapshot" text;
ALTER TABLE "usage" ADD "reserved_amount" bigint DEFAULT 0 NOT NULL;
CREATE TABLE IF NOT EXISTS "public_shares" (
	"id" text PRIMARY KEY NOT NULL,
	"user_id" text NOT NULL,
	"conversation_id" text NOT NULL,
	"token" text NOT NULL,
	"title" text NOT NULL,
	"snapshot" text NOT NULL,
	"created_at" bigint NOT NULL,
	FOREIGN KEY ("conversation_id") REFERENCES "conversations"("id") ON UPDATE no action ON DELETE cascade
);

CREATE UNIQUE INDEX IF NOT EXISTS "public_shares_token_unique" ON "public_shares" ("token");
CREATE INDEX IF NOT EXISTS "public_shares_owner" ON "public_shares" ("user_id","created_at");
CREATE TABLE IF NOT EXISTS "workspace_settings" (
	"user_id" text PRIMARY KEY NOT NULL,
	"settings" text NOT NULL,
	"updated_at" bigint NOT NULL
);

CREATE TABLE IF NOT EXISTS "scheduled_tasks" (
  "id" text PRIMARY KEY NOT NULL,
  "user_id" text NOT NULL,
  "title" text NOT NULL,
  "prompt" text NOT NULL,
  "model" text NOT NULL,
  "timezone" text NOT NULL,
  "recurrence" text NOT NULL CHECK ("recurrence" IN ('once','daily','weekly')),
  "scheduled_at" bigint NOT NULL,
  "next_run" bigint,
  "last_run" bigint,
  "last_error" text,
  "last_conversation_id" text,
  "enabled" bigint NOT NULL DEFAULT 0 CHECK ("enabled" IN (0,1)),
  "status" text NOT NULL DEFAULT 'draft' CHECK ("status" IN ('draft','active','paused','running','completed','error')),
  "run_token" text,
  "locked_until" bigint,
  "created_at" bigint NOT NULL,
  "updated_at" bigint NOT NULL
);

CREATE INDEX IF NOT EXISTS "scheduled_tasks_owner" ON "scheduled_tasks" ("user_id","created_at");

CREATE INDEX IF NOT EXISTS "scheduled_tasks_due" ON "scheduled_tasks" ("enabled","next_run");

CREATE TABLE IF NOT EXISTS media_assets (
 id TEXT PRIMARY KEY,
 user_id TEXT NOT NULL,
 kind TEXT NOT NULL CHECK(kind IN ('image','video','music','reference')),
 prompt TEXT NOT NULL DEFAULT '',
 model TEXT NOT NULL DEFAULT '',
 status TEXT NOT NULL CHECK(status IN ('processing','complete','error')),
 object_key TEXT,
 mime_type TEXT,
 size bigint NOT NULL DEFAULT 0,
 job TEXT,
 usage_id TEXT,
 error TEXT,
 created_at bigint NOT NULL,
 updated_at bigint NOT NULL
);
CREATE INDEX IF NOT EXISTS media_owner ON media_assets(user_id,created_at);
CREATE TABLE IF NOT EXISTS browser_sessions (
 id TEXT PRIMARY KEY,
 user_id TEXT NOT NULL,
 url TEXT NOT NULL,
 title TEXT NOT NULL,
 content TEXT NOT NULL,
 created_at bigint NOT NULL
);
CREATE INDEX IF NOT EXISTS browser_sessions_owner ON browser_sessions(user_id,created_at);
CREATE TABLE IF NOT EXISTS work_artifacts (
 id TEXT PRIMARY KEY,
 user_id TEXT NOT NULL,
 conversation_id TEXT NOT NULL,
 name TEXT NOT NULL,
 object_key TEXT NOT NULL,
 mime_type TEXT NOT NULL,
 size bigint NOT NULL,
 created_at bigint NOT NULL
);
CREATE INDEX IF NOT EXISTS work_artifacts_owner ON work_artifacts(user_id,created_at);
CREATE INDEX IF NOT EXISTS work_artifacts_conversation ON work_artifacts(conversation_id);
