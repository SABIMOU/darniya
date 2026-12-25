package ma.darniya.api

import kotlinx.coroutines.channels.SendChannel
import kotlinx.serialization.json.Json
import java.sql.Connection
import java.sql.ResultSet
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

/**
 * Connexions temps réel de cette instance. Le temps réel est un confort : la base reste la référence
 * et l'application recharge l'historique quand elle se reconnecte.
 */
class Live {
    private val connections = ConcurrentHashMap<UUID, Set<SendChannel<String>>>()

    fun join(user: UUID, channel: SendChannel<String>) {
        connections.merge(user, setOf(channel)) { a, b -> a + b }
    }

    fun leave(user: UUID, channel: SendChannel<String>) {
        connections.computeIfPresent(user) { _, all -> (all - channel).ifEmpty { null } }
    }

    fun push(user: UUID, event: Event) {
        val text = Json.encodeToString(Event.serializer(), event)
        // trySend n'attend jamais : un téléphone lent ne ralentit pas l'expéditeur.
        connections[user]?.forEach { it.trySend(text) }
    }
}

class Messaging(private val db: Db, private val cipher: MessageCipher, private val live: Live) {

    suspend fun conversations(me: UUID): List<Conversation> = db.tx {
        query(
            """SELECT p.*, c.id AS cid, m.*,
                 (SELECT count(*) FROM messages u WHERE u.conversation_id = c.id AND u.sender_id <> ? AND u.read_at IS NULL) AS unread
               FROM conversations c
               JOIN profiles p ON p.user_id = CASE WHEN c.user_a = ? THEN c.user_b ELSE c.user_a END
               LEFT JOIN LATERAL (SELECT id AS message_id, conversation_id, sender_id, client_id, body_encrypted, created_at, read_at
                                  FROM messages WHERE conversation_id = c.id ORDER BY id DESC LIMIT 1) m ON true
               WHERE ? IN (c.user_a, c.user_b)
                 AND NOT EXISTS (SELECT 1 FROM blocks b WHERE (b.blocker = c.user_a AND b.blocked = c.user_b)
                                                          OR (b.blocker = c.user_b AND b.blocked = c.user_a))
               ORDER BY coalesce(m.created_at, c.created_at) DESC""",
            me, me, me,
        ) {
            it.getLong("message_id")
            val last = if (it.wasNull()) null else it.toMessage()
            Conversation(it.uuid("cid").toString(), it.toPublicProfile(matched = true), last, it.getInt("unread"))
        }
    }

    /** Pagination par identifiant : contrairement à OFFSET, un nouveau message ne décale pas les pages. */
    suspend fun history(me: UUID, conversation: UUID, before: Long?, limit: Int): List<Message> = db.tx {
        otherMember(me, conversation)
        query(
            """SELECT id AS message_id, conversation_id, sender_id, client_id, body_encrypted, created_at, read_at
               FROM messages WHERE conversation_id = ? AND id < ? ORDER BY id DESC LIMIT ?""",
            conversation, before ?: Long.MAX_VALUE, limit.coerceIn(1, 100),
        ) { it.toMessage() }
    }

    suspend fun send(me: UUID, conversation: UUID, clientId: UUID, body: String): Message {
        val text = body.trim()
        if (text.isEmpty() || text.length > Rules.MAX_MESSAGE) invalid("message_length")
        val (other, message, isNew) = db.tx {
            val other = otherMember(me, conversation)
            val created = exec(
                """INSERT INTO messages (conversation_id, sender_id, client_id, body_encrypted) VALUES (?, ?, ?, ?)
                   ON CONFLICT (sender_id, client_id) DO NOTHING""",
                conversation, me, clientId, cipher.encrypt(text, conversation),
            )
            val stored = query(
                """SELECT id AS message_id, conversation_id, sender_id, client_id, body_encrypted, created_at, read_at
                   FROM messages WHERE sender_id = ? AND client_id = ? AND conversation_id = ?""",
                me, clientId, conversation,
            ) { it.toMessage() }.firstOrNull() ?: conflict("client_id_reused")
            Triple(other, stored, created == 1)
        }
        if (isNew) live.push(other, Event("message", message, message.conversationId))
        return message
    }

    suspend fun markRead(me: UUID, conversation: UUID) {
        val (other, count) = db.tx {
            val other = otherMember(me, conversation)
            other to exec(
                "UPDATE messages SET read_at = now() WHERE conversation_id = ? AND sender_id = ? AND read_at IS NULL",
                conversation, other,
            )
        }
        if (count > 0) live.push(other, Event("read", conversationId = conversation.toString()))
    }

    suspend fun sentBy(me: UUID): List<Message> = db.tx {
        query(
            """SELECT id AS message_id, conversation_id, sender_id, client_id, body_encrypted, created_at, read_at
               FROM messages WHERE sender_id = ? ORDER BY id""", me,
        ) { it.toMessage() }
    }

    /** Contrôle d'accès commun : même réponse 404 si la conversation n'existe pas, est étrangère ou bloquée. */
    private fun Connection.otherMember(me: UUID, conversation: UUID): UUID {
        val other = query(
            """SELECT CASE WHEN user_a = ? THEN user_b ELSE user_a END AS other FROM conversations
               WHERE id = ? AND ? IN (user_a, user_b)""", me, conversation, me,
        ) { it.uuid("other") }.firstOrNull() ?: notFound()
        if (blocked(me, other)) notFound()
        return other
    }

    private fun ResultSet.toMessage(): Message {
        val conversation = uuid("conversation_id")
        return Message(
            id = getLong("message_id"),
            conversationId = conversation.toString(),
            clientId = uuid("client_id").toString(),
            senderId = uuid("sender_id").toString(),
            body = cipher.decrypt(getBytes("body_encrypted"), conversation),
            createdAt = instant("created_at"),
            readAt = getObject("read_at")?.let { instant("read_at") },
        )
    }
}
