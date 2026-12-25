package ma.darniya.api

import io.ktor.http.HttpStatusCode
import kotlinx.serialization.Serializable

class ApiException(val status: HttpStatusCode, val code: String) : RuntimeException(code)

fun invalid(code: String): Nothing = throw ApiException(HttpStatusCode.UnprocessableEntity, code)
fun notFound(): Nothing = throw ApiException(HttpStatusCode.NotFound, "not_found")
fun conflict(code: String): Nothing = throw ApiException(HttpStatusCode.Conflict, code)
fun unauthorized(code: String): Nothing = throw ApiException(HttpStatusCode.Unauthorized, code)

@Serializable data class ErrorBody(val code: String)

@Serializable data class RegisterRequest(val email: String, val password: String, val profile: ProfileInput)
@Serializable data class LoginRequest(val email: String, val password: String)
@Serializable data class RefreshRequest(val refreshToken: String)
@Serializable data class TokenPair(val accessToken: String, val refreshToken: String, val userId: String)
@Serializable data class PasswordRequest(val password: String)

@Serializable
data class ProfileInput(
    val firstName: String,
    val lastName: String,
    val gender: String,
    val birthDate: String,
    val city: String,
    val maritalStatus: String,
    val profession: String = "",
    val bio: String = "",
    val horizon: String,
    val children: String,
    val canRelocate: Boolean = false,
    val priorities: List<String> = emptyList(),
    val visible: Boolean = true,
)

@Serializable data class Me(val id: String, val email: String, val profile: ProfileInput)

/** Ce qu'une autre personne peut voir. [lastName] reste vide tant que l'intérêt n'est pas réciproque. */
@Serializable
data class PublicProfile(
    val id: String,
    val firstName: String,
    val lastName: String? = null,
    val age: Int,
    val city: String,
    val maritalStatus: String,
    val profession: String,
    val bio: String,
    val horizon: String,
    val children: String,
    val canRelocate: Boolean,
    val priorities: List<String>,
    val isDemo: Boolean,
)

@Serializable data class Compatibility(val score: Int, val reasons: List<String>)
@Serializable data class Suggestion(val profile: PublicProfile, val compatibility: Compatibility)

@Serializable data class InterestRequest(val toUserId: String, val note: String = "")
@Serializable data class Interest(val id: String, val profile: PublicProfile, val note: String, val status: String, val createdAt: String)
@Serializable data class Interests(val received: List<Interest>, val sent: List<Interest>)
@Serializable data class InterestResult(val status: String, val conversationId: String? = null)

@Serializable data class Conversation(val id: String, val profile: PublicProfile, val lastMessage: Message? = null, val unread: Int)
@Serializable data class SendMessage(val clientId: String, val body: String)
@Serializable data class Message(
    val id: Long, val conversationId: String, val clientId: String, val senderId: String,
    val body: String, val createdAt: String, val readAt: String? = null,
)

@Serializable data class TargetRequest(val userId: String)
@Serializable data class ReportRequest(val userId: String, val reason: String, val details: String = "")

@Serializable data class Export(val me: Me, val interests: Interests, val messagesSent: List<Message>)

/** Évènement poussé en temps réel : `message`, `read`, `interest` ou `match`. */
@Serializable data class Event(val type: String, val message: Message? = null, val conversationId: String? = null)
