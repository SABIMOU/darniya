package ma.darniya.api

import com.auth0.jwt.exceptions.JWTVerificationException
import io.ktor.http.HttpHeaders
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.Url
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.ApplicationCall
import io.ktor.server.application.install
import io.ktor.server.application.log
import io.ktor.server.auth.Authentication
import io.ktor.server.auth.authenticate
import io.ktor.server.auth.jwt.JWTPrincipal
import io.ktor.server.auth.jwt.jwt
import io.ktor.server.auth.principal
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.plugins.BadRequestException
import io.ktor.server.plugins.calllogging.CallLogging
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.plugins.cors.routing.CORS
import io.ktor.server.plugins.origin
import io.ktor.server.plugins.ratelimit.RateLimit
import io.ktor.server.plugins.ratelimit.RateLimitName
import io.ktor.server.plugins.ratelimit.rateLimit
import io.ktor.server.plugins.statuspages.StatusPages
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.put
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.websocket.WebSockets
import io.ktor.server.websocket.pingPeriod
import io.ktor.server.websocket.webSocket
import io.ktor.websocket.CloseReason
import io.ktor.websocket.Frame
import io.ktor.websocket.close
import io.ktor.websocket.readText
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull
import kotlinx.serialization.json.Json
import java.util.UUID
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

fun main() {
    val config = Config.fromEnv()
    val db = Db(config.dbUrl, config.dbUser, config.dbPassword)
    db.migrate()
    embeddedServer(Netty, port = config.port) { api(config, db) }.start(wait = true)
}

private fun ApplicationCall.userId(): UUID = UUID.fromString(principal<JWTPrincipal>()!!.subject)

private fun id(raw: String?): UUID = try {
    UUID.fromString(raw)
} catch (_: RuntimeException) {
    invalid("id_invalid")
}

fun Application.api(config: Config, db: Db) {
    val tokens = Tokens(config.jwtSecret)
    val live = Live()
    val accounts = Accounts(db, tokens)
    val relations = Relations(db, live)
    val messaging = Messaging(db, MessageCipher(config.messageKey), live)

    if (config.seedDemo) runBlocking { DemoSeed(db, accounts).run() }

    install(ContentNegotiation) { json(Json { ignoreUnknownKeys = true }) }
    // Le format par défaut journalise méthode, chemin et statut : ni jeton, ni corps de requête.
    install(CallLogging)
    install(WebSockets) {
        pingPeriod = 30.seconds
        maxFrameSize = 8 * 1024
    }
    install(CORS) {
        if (!config.production) allowOrigins { Url(it).host == "localhost" }
        allowOrigins { it in config.allowedOrigins }
        allowHeader(HttpHeaders.Authorization)
        allowHeader(HttpHeaders.ContentType)
        allowMethod(HttpMethod.Put)
    }
    install(RateLimit) {
        register(RateLimitName("auth")) {
            rateLimiter(limit = config.authAttemptsPerMinute, refillPeriod = 1.minutes)
            requestKey { it.request.origin.remoteHost }
        }
    }
    install(StatusPages) {
        exception<ApiException> { call, e -> call.respond(e.status, ErrorBody(e.code)) }
        exception<BadRequestException> { call, _ -> call.respond(HttpStatusCode.BadRequest, ErrorBody("bad_request")) }
        exception<Throwable> { call, e ->
            // Le détail reste dans les journaux, jamais dans la réponse.
            call.application.log.error("Erreur non prévue", e)
            call.respond(HttpStatusCode.InternalServerError, ErrorBody("server_error"))
        }
        status(HttpStatusCode.TooManyRequests) { call, status -> call.respond(status, ErrorBody("too_many_attempts")) }
    }
    install(Authentication) {
        jwt {
            verifier(tokens.verifier)
            // Le compte est relu à chaque appel : un jeton encore valide ne survit pas à une suppression.
            validate { credential ->
                credential.subject?.let(UUID::fromString)?.takeIf { accounts.exists(it) }?.let { JWTPrincipal(credential.payload) }
            }
            challenge { _, _ -> call.respond(HttpStatusCode.Unauthorized, ErrorBody("unauthorized")) }
        }
    }

    routing {
        get("/health") {
            db.tx { query("SELECT 1") { } }
            call.respond(mapOf("status" to "ok"))
        }

        route("/v1") {
            rateLimit(RateLimitName("auth")) {
                post("/auth/register") { call.respond(HttpStatusCode.Created, accounts.register(call.receive())) }
                post("/auth/login") { call.respond(accounts.login(call.receive())) }
            }
            post("/auth/refresh") { call.respond(accounts.refresh(call.receive<RefreshRequest>().refreshToken)) }
            post("/auth/logout") {
                accounts.logout(call.receive<RefreshRequest>().refreshToken)
                call.respond(HttpStatusCode.NoContent)
            }

            authenticate {
                get("/me") { call.respond(accounts.me(call.userId())) }
                put("/me") { call.respond(accounts.update(call.userId(), call.receive())) }
                post("/me/delete") {
                    accounts.delete(call.userId(), call.receive<PasswordRequest>().password)
                    call.respond(HttpStatusCode.NoContent)
                }
                get("/me/export") {
                    val me = call.userId()
                    call.respond(Export(accounts.me(me), relations.interests(me), messaging.sentBy(me)))
                }

                get("/discover") {
                    val q = call.request.queryParameters
                    call.respond(
                        relations.discover(
                            call.userId(),
                            minAge = q["minAge"]?.toIntOrNull() ?: Rules.MIN_AGE,
                            maxAge = q["maxAge"]?.toIntOrNull() ?: 100,
                            city = q["city"]?.trim()?.ifEmpty { null },
                        ),
                    )
                }

                get("/interests") { call.respond(relations.interests(call.userId())) }
                post("/interests") {
                    val request = call.receive<InterestRequest>()
                    call.respond(HttpStatusCode.Created, relations.express(call.userId(), id(request.toUserId), request.note))
                }
                post("/interests/{id}/accept") { call.respond(relations.decide(call.userId(), id(call.parameters["id"]), true)) }
                post("/interests/{id}/decline") { call.respond(relations.decide(call.userId(), id(call.parameters["id"]), false)) }

                get("/conversations") { call.respond(messaging.conversations(call.userId())) }
                get("/conversations/{id}/messages") {
                    val q = call.request.queryParameters
                    call.respond(
                        messaging.history(
                            call.userId(), id(call.parameters["id"]), q["before"]?.toLongOrNull(), q["limit"]?.toIntOrNull() ?: 50,
                        ),
                    )
                }
                post("/conversations/{id}/messages") {
                    val request = call.receive<SendMessage>()
                    call.respond(
                        HttpStatusCode.Created,
                        messaging.send(call.userId(), id(call.parameters["id"]), id(request.clientId), request.body),
                    )
                }
                post("/conversations/{id}/read") {
                    messaging.markRead(call.userId(), id(call.parameters["id"]))
                    call.respond(HttpStatusCode.NoContent)
                }

                post("/blocks") {
                    relations.block(call.userId(), id(call.receive<TargetRequest>().userId))
                    call.respond(HttpStatusCode.NoContent)
                }
                post("/reports") {
                    val request = call.receive<ReportRequest>()
                    relations.report(call.userId(), id(request.userId), request)
                    call.respond(HttpStatusCode.NoContent)
                }
            }

            // Le jeton arrive dans le premier message et non dans l'URL, qui finirait dans les journaux.
            webSocket("/live") {
                val first = withTimeoutOrNull(5.seconds) { incoming.receiveCatching().getOrNull() } as? Frame.Text
                val token = try {
                    first?.let { tokens.verifier.verify(it.readText()) }
                } catch (_: JWTVerificationException) {
                    null
                }
                val user = token?.subject?.let(UUID::fromString)
                if (user == null || !accounts.exists(user)) {
                    return@webSocket close(CloseReason(CloseReason.Codes.VIOLATED_POLICY, "unauthorized"))
                }
                val outbox = Channel<String>(64, BufferOverflow.DROP_OLDEST)
                live.join(user, outbox)
                try {
                    send(Frame.Text("""{"type":"ready"}"""))
                    val writer = launch { for (text in outbox) send(Frame.Text(text)) }
                    // La connexion se ferme avec le jeton d'accès ; l'application en ouvre une nouvelle.
                    val remaining = token.expiresAt.time - System.currentTimeMillis()
                    withTimeoutOrNull(remaining) { for (frame in incoming) Unit }
                    writer.cancel()
                    close(CloseReason(CloseReason.Codes.NORMAL, "renew"))
                } finally {
                    live.leave(user, outbox)
                }
            }
        }
    }
}
