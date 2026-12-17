CREATE TABLE identity_links (
  issuer text NOT NULL, subject text NOT NULL, user_id text NOT NULL UNIQUE,
  PRIMARY KEY(issuer,subject)
);
REVOKE ALL ON identity_links FROM PUBLIC;

CREATE FUNCTION json_patch(original text, patch text) RETURNS text
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
  result jsonb := original::jsonb;
  delta jsonb := patch::jsonb;
  field record;
BEGIN
  IF jsonb_typeof(delta) <> 'object' THEN RETURN delta::text; END IF;
  IF jsonb_typeof(result) <> 'object' THEN result := '{}'::jsonb; END IF;
  FOR field IN SELECT * FROM jsonb_each(delta) LOOP
    IF field.value = 'null'::jsonb THEN
      result := result - field.key;
    ELSE
      result := jsonb_set(result, ARRAY[field.key],
        prism_import.json_patch(coalesce((result->field.key)::text,'null'),field.value::text)::jsonb);
    END IF;
  END LOOP;
  RETURN result::text;
END $$;
