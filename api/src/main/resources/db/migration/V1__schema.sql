CREATE TABLE users (
    id            uuid PRIMARY KEY,
    email         text        NOT NULL,
    password_hash text        NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now()
);
-- Deux adresses qui ne diffèrent que par la casse désignent le même compte.
CREATE UNIQUE INDEX users_email_unique ON users (lower(email));

CREATE TABLE profiles (
    user_id        uuid PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
    first_name     text    NOT NULL,
    last_name      text    NOT NULL,
    gender         text    NOT NULL CHECK (gender IN ('female', 'male')),
    birth_date     date    NOT NULL,
    city           text    NOT NULL,
    marital_status text    NOT NULL CHECK (marital_status IN ('single', 'divorced', 'widowed')),
    profession     text    NOT NULL DEFAULT '',
    bio            text    NOT NULL DEFAULT '',
    horizon        text    NOT NULL CHECK (horizon IN ('six_months', 'one_year', 'two_years')),
    children       text    NOT NULL CHECK (children IN ('yes', 'no', 'open')),
    can_relocate   boolean NOT NULL DEFAULT false,
    priorities     text[]  NOT NULL DEFAULT '{}',
    visible        boolean NOT NULL DEFAULT true,
    is_demo        boolean NOT NULL DEFAULT false
);
-- Sert la recherche : genre recherché, puis tranche d'âge, parmi les profils visibles.
CREATE INDEX profiles_discover ON profiles (gender, birth_date) WHERE visible;

CREATE TABLE refresh_tokens (
    id         uuid PRIMARY KEY,
    user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    family_id  uuid        NOT NULL,
    token_hash text        NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    used_at    timestamptz,
    revoked_at timestamptz
);
CREATE INDEX refresh_tokens_family ON refresh_tokens (family_id);
CREATE INDEX refresh_tokens_user ON refresh_tokens (user_id);

CREATE TABLE interests (
    id         uuid PRIMARY KEY,
    from_user  uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    to_user    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    note       text        NOT NULL DEFAULT '',
    status     text        NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'declined')),
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (from_user, to_user),
    CHECK (from_user <> to_user)
);
CREATE INDEX interests_received ON interests (to_user, status);

CREATE TABLE conversations (
    id         uuid PRIMARY KEY,
    user_a     uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    user_b     uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    -- L'ordre imposé garantit une seule conversation par couple de personnes.
    UNIQUE (user_a, user_b),
    CHECK (user_a < user_b)
);
CREATE INDEX conversations_user_b ON conversations (user_b);

CREATE TABLE messages (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    conversation_id uuid        NOT NULL REFERENCES conversations (id) ON DELETE CASCADE,
    sender_id       uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    client_id       uuid        NOT NULL,
    body_encrypted  bytea       NOT NULL,
    created_at      timestamptz NOT NULL DEFAULT now(),
    read_at         timestamptz,
    -- Un renvoi après coupure réseau ne crée pas de doublon.
    UNIQUE (sender_id, client_id)
);
CREATE INDEX messages_page ON messages (conversation_id, id DESC);

CREATE TABLE blocks (
    blocker    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    blocked    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (blocker, blocked)
);
CREATE INDEX blocks_blocked ON blocks (blocked);

CREATE TABLE reports (
    id         uuid PRIMARY KEY,
    -- Le signalement survit à la suppression des comptes, sans garder l'identité.
    reporter   uuid        REFERENCES users (id) ON DELETE SET NULL,
    reported   uuid        REFERENCES users (id) ON DELETE SET NULL,
    reason     text        NOT NULL CHECK (reason IN ('fake', 'disrespect', 'money', 'other')),
    details    text        NOT NULL DEFAULT '',
    created_at timestamptz NOT NULL DEFAULT now()
);
