package ma.darniya.api

import java.sql.Connection
import java.sql.ResultSet
import java.time.LocalDate
import java.time.OffsetDateTime
import java.util.UUID

fun ResultSet.toProfile() = ProfileInput(
    firstName = getString("first_name"),
    lastName = getString("last_name"),
    gender = getString("gender"),
    birthDate = getObject("birth_date", LocalDate::class.java).toString(),
    city = getString("city"),
    maritalStatus = getString("marital_status"),
    profession = getString("profession"),
    bio = getString("bio"),
    horizon = getString("horizon"),
    children = getString("children"),
    canRelocate = getBoolean("can_relocate"),
    priorities = strings("priorities"),
    visible = getBoolean("visible"),
)

/** Seul point de sortie d'un profil vers une autre personne : le masquage du nom se décide ici. */
fun ResultSet.toPublicProfile(matched: Boolean): PublicProfile {
    val p = toProfile()
    return PublicProfile(
        id = uuid("user_id").toString(),
        firstName = p.firstName,
        lastName = p.lastName.takeIf { matched },
        age = Rules.age(LocalDate.parse(p.birthDate)),
        city = p.city,
        maritalStatus = p.maritalStatus,
        profession = p.profession,
        bio = p.bio,
        horizon = p.horizon,
        children = p.children,
        canRelocate = p.canRelocate,
        priorities = p.priorities,
        isDemo = getBoolean("is_demo"),
    )
}

class Accounts(private val db: Db, private val tokens: Tokens) {

    suspend fun register(request: RegisterRequest, demo: Boolean = false): TokenPair {
        val email = Rules.email(request.email)
        Rules.password(request.password)
        val profile = Rules.profile(request.profile)
        val hash = Passwords.hash(request.password)
        return db.tx {
            val id = UUID.randomUUID()
            val created = exec(
                "INSERT INTO users (id, email, password_hash) VALUES (?, ?, ?) ON CONFLICT DO NOTHING",
                id, email, hash,
            )
            if (created == 0) conflict("email_taken")
            exec(
                """INSERT INTO profiles (first_name, last_name, gender, birth_date, city, marital_status, profession,
                   bio, horizon, children, can_relocate, priorities, visible, user_id, is_demo)
                   VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                *columns(profile), id, demo,
            )
            openSession(id)
        }
    }

    suspend fun login(request: LoginRequest): TokenPair {
        val found = db.tx {
            query("SELECT id, password_hash FROM users WHERE lower(email) = ?", request.email.trim().lowercase()) {
                it.uuid("id") to it.getString("password_hash")
            }.firstOrNull()
        }
        // Même réponse et même durée pour une adresse inconnue et un mauvais mot de passe.
        if (!Passwords.verify(request.password, found?.second)) unauthorized("bad_credentials")
        return db.tx { openSession(found!!.first) }
    }

    /**
     * Rotation : chaque jeton de renouvellement sert une seule fois. S'il est présenté à nouveau,
     * il a pu être volé, donc toute la famille issue de la même connexion est révoquée.
     */
    suspend fun refresh(token: String): TokenPair {
        val fingerprint = tokens.fingerprint(token)
        val pair = db.tx {
            val session = query(
                """UPDATE refresh_tokens SET used_at = now()
                   WHERE token_hash = ? AND used_at IS NULL AND revoked_at IS NULL AND expires_at > now()
                   RETURNING user_id, family_id""",
                fingerprint,
            ) { it.uuid("user_id") to it.uuid("family_id") }.firstOrNull()
            if (session == null) {
                revokeFamily(fingerprint)
                null
            } else {
                openSession(session.first, session.second)
            }
        }
        return pair ?: unauthorized("session_expired")
    }

    suspend fun logout(token: String) = db.tx { revokeFamily(tokens.fingerprint(token)) }

    suspend fun exists(id: UUID): Boolean = db.tx { query("SELECT 1 FROM users WHERE id = ?", id) { true }.isNotEmpty() }

    suspend fun me(id: UUID): Me = db.tx {
        query("SELECT p.*, u.email FROM profiles p JOIN users u ON u.id = p.user_id WHERE p.user_id = ?", id) {
            Me(id.toString(), it.getString("email"), it.toProfile())
        }.firstOrNull() ?: notFound()
    }

    suspend fun update(id: UUID, input: ProfileInput): Me {
        val profile = Rules.profile(input)
        db.tx {
            // Genre et date de naissance sont fixés à l'inscription.
            val current = query("SELECT * FROM profiles WHERE user_id = ?", id) { it.toProfile() }.firstOrNull() ?: notFound()
            if (current.gender != profile.gender || current.birthDate != profile.birthDate) invalid("identity_locked")
            exec(
                """UPDATE profiles SET first_name = ?, last_name = ?, gender = ?, birth_date = ?, city = ?,
                   marital_status = ?, profession = ?, bio = ?, horizon = ?, children = ?, can_relocate = ?,
                   priorities = ?, visible = ? WHERE user_id = ?""",
                *columns(profile), id,
            )
        }
        return me(id)
    }

    /** Suppression réelle : les clés étrangères effacent profil, intérêts, conversations et messages. */
    suspend fun delete(id: UUID, password: String) {
        val hash = db.tx { query("SELECT password_hash FROM users WHERE id = ?", id) { it.getString(1) }.firstOrNull() }
        if (!Passwords.verify(password, hash)) throw ApiException(io.ktor.http.HttpStatusCode.Forbidden, "bad_credentials")
        db.tx { exec("DELETE FROM users WHERE id = ?", id) }
    }

    private fun Connection.revokeFamily(fingerprint: String) = exec(
        """UPDATE refresh_tokens SET revoked_at = now() WHERE revoked_at IS NULL
           AND family_id = (SELECT family_id FROM refresh_tokens WHERE token_hash = ?)""",
        fingerprint,
    )

    private fun Connection.openSession(user: UUID, family: UUID = UUID.randomUUID()): TokenPair {
        val refresh = tokens.newRefresh()
        exec(
            "INSERT INTO refresh_tokens (id, user_id, family_id, token_hash, expires_at) VALUES (?, ?, ?, ?, ?)",
            UUID.randomUUID(), user, family, tokens.fingerprint(refresh), OffsetDateTime.now().plus(Tokens.REFRESH_LIFETIME),
        )
        return TokenPair(tokens.access(user), refresh, user.toString())
    }

    private fun columns(p: ProfileInput): Array<Any?> = arrayOf(
        p.firstName, p.lastName, p.gender, LocalDate.parse(p.birthDate), p.city, p.maritalStatus, p.profession,
        p.bio, p.horizon, p.children, p.canRelocate, p.priorities, p.visible,
    )
}
