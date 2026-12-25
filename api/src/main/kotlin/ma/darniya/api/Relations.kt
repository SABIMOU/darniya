package ma.darniya.api

import java.sql.Connection
import java.time.LocalDate
import java.util.UUID

/** Vrai si l'une des deux personnes a bloqué l'autre. */
fun Connection.blocked(a: UUID, b: UUID): Boolean = query(
    "SELECT 1 FROM blocks WHERE (blocker = ? AND blocked = ?) OR (blocker = ? AND blocked = ?)", a, b, b, a,
) { true }.isNotEmpty()

/** Suggestions, demandes d'échange, blocages et signalements. */
class Relations(private val db: Db, private val live: Live) {

    suspend fun discover(me: UUID, minAge: Int, maxAge: Int, city: String?): List<Suggestion> {
        if (minAge < Rules.MIN_AGE || maxAge < minAge || maxAge > 100) invalid("age_range_invalid")
        val today = LocalDate.now()
        return db.tx {
            val mine = query("SELECT * FROM profiles WHERE user_id = ?", me) { it.toProfile() }.firstOrNull() ?: notFound()
            query(
                """SELECT p.* FROM profiles p
                   WHERE p.visible AND p.gender <> ? AND p.birth_date > ? AND p.birth_date <= ?
                     AND (?::text IS NULL OR lower(p.city) = lower(?::text))
                     AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = ? AND b.blocked = p.user_id)
                                                              OR (b.blocker = p.user_id AND b.blocked = ?))
                     AND NOT EXISTS (SELECT 1 FROM interests i WHERE (i.from_user = ? AND i.to_user = p.user_id)
                                                                 OR (i.from_user = p.user_id AND i.to_user = ?))
                   ORDER BY p.user_id LIMIT 200""",
                mine.gender, today.minusYears(maxAge + 1L), today.minusYears(minAge.toLong()), city, city, me, me, me, me,
            ) { Suggestion(it.toPublicProfile(matched = false), Matching.compare(mine, it.toProfile(), today)) }
                .sortedByDescending { it.compatibility.score }
                .take(50)
        }
    }

    suspend fun express(me: UUID, to: UUID, note: String): InterestResult {
        val text = note.trim()
        if (text.length > Rules.MAX_NOTE) invalid("note_too_long")
        if (me == to) invalid("self")
        val result = db.tx {
            // Deux personnes peuvent se choisir au même instant : ce verrou traite le couple une demande à la fois.
            query("SELECT pg_advisory_xact_lock(hashtext(?))", listOf(me, to).map { it.toString() }.sorted().joinToString()) { }
            val reachable = query(
                """SELECT 1 FROM profiles mine JOIN profiles other ON other.user_id = ?
                   WHERE mine.user_id = ? AND other.visible AND other.gender <> mine.gender""", to, me,
            ) { true }.isNotEmpty()
            if (!reachable || blocked(me, to)) notFound()

            val reverse = query("SELECT id, status FROM interests WHERE from_user = ? AND to_user = ?", to, me) {
                it.uuid("id") to it.getString("status")
            }.firstOrNull()
            when (reverse?.second) {
                "pending" -> accept(reverse.first, me, to)
                null -> {
                    val created = exec(
                        "INSERT INTO interests (id, from_user, to_user, note) VALUES (?, ?, ?, ?) ON CONFLICT DO NOTHING",
                        UUID.randomUUID(), me, to, text,
                    )
                    if (created == 0) conflict("already_sent")
                    InterestResult("pending")
                }
                else -> conflict("already_decided")
            }
        }
        live.push(to, Event(if (result.conversationId != null) "match" else "interest", conversationId = result.conversationId))
        return result
    }

    suspend fun decide(me: UUID, interest: UUID, accepted: Boolean): InterestResult {
        val (from, result) = db.tx {
            // Seule la personne qui a reçu la demande peut y répondre, et une seule fois.
            val from = query(
                "SELECT from_user FROM interests WHERE id = ? AND to_user = ? AND status = 'pending' FOR UPDATE", interest, me,
            ) { it.uuid("from_user") }.firstOrNull() ?: notFound()
            if (blocked(me, from)) notFound()
            from to if (accepted) {
                accept(interest, me, from)
            } else {
                exec("UPDATE interests SET status = 'declined' WHERE id = ?", interest)
                InterestResult("declined")
            }
        }
        live.push(from, Event(if (accepted) "match" else "interest", conversationId = result.conversationId))
        return result
    }

    private fun Connection.accept(interest: UUID, a: UUID, b: UUID): InterestResult {
        exec("UPDATE interests SET status = 'accepted' WHERE id = ?", interest)
        val id = UUID.randomUUID()
        // PostgreSQL compare les uuid octet par octet, comme leur écriture ; UUID.compareTo de Java, non.
        val (first, second) = listOf(a, b).sortedBy { it.toString() }
        exec("INSERT INTO conversations (id, user_a, user_b) VALUES (?, ?, ?)", id, first, second)
        return InterestResult("accepted", id.toString())
    }

    suspend fun interests(me: UUID): Interests = db.tx {
        fun list(mine: String, other: String, filter: String) = query(
            """SELECT p.*, i.id, i.note, i.status, i.created_at FROM interests i JOIN profiles p ON p.user_id = i.$other
               WHERE i.$mine = ? $filter
                 AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = i.from_user AND b.blocked = i.to_user)
                                                          OR (b.blocker = i.to_user AND b.blocked = i.from_user))
               ORDER BY i.created_at DESC""",
            me,
        ) {
            val status = it.getString("status")
            Interest(it.uuid("id").toString(), it.toPublicProfile(status == "accepted"), it.getString("note"), status, it.instant("created_at"))
        }
        Interests(
            received = list("to_user", "from_user", "AND i.status = 'pending'"),
            sent = list("from_user", "to_user", ""),
        )
    }

    suspend fun block(me: UUID, target: UUID) {
        if (me == target) invalid("self")
        db.tx {
            requireUser(target)
            exec("INSERT INTO blocks (blocker, blocked) VALUES (?, ?) ON CONFLICT DO NOTHING", me, target)
        }
    }

    suspend fun report(me: UUID, target: UUID, request: ReportRequest) {
        if (request.reason !in Rules.REPORT_REASONS) invalid("reason_invalid")
        if (request.details.length > 1000) invalid("details_too_long")
        if (me == target) invalid("self")
        db.tx {
            requireUser(target)
            exec(
                "INSERT INTO reports (id, reporter, reported, reason, details) VALUES (?, ?, ?, ?, ?)",
                UUID.randomUUID(), me, target, request.reason, request.details.trim(),
            )
        }
    }

    private fun Connection.requireUser(id: UUID) {
        if (query("SELECT 1 FROM users WHERE id = ?", id) { true }.isEmpty()) notFound()
    }
}
