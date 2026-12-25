package ma.darniya.api

import io.ktor.client.HttpClient
import io.ktor.client.call.body
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.client.plugins.websocket.WebSockets
import io.ktor.client.plugins.websocket.webSocketSession
import io.ktor.client.request.bearerAuth
import io.ktor.client.request.get
import io.ktor.client.request.post
import io.ktor.client.request.put
import io.ktor.client.request.setBody
import io.ktor.client.statement.HttpResponse
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.testing.testApplication
import io.ktor.websocket.Frame
import io.ktor.websocket.readText
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import java.time.LocalDate
import java.util.UUID
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

fun sampleProfile(name: String, gender: String) = ProfileInput(
    name, "Test", gender, "1996-04-02", "Casablanca", "single", "Test", "Bio", "one_year", "yes",
    false, listOf("family", "communication", "stability"),
)

/** Parcours complets contre un vrai PostgreSQL, car les verrous et contraintes font partie du comportement. */
class ApiTest {
    private val env = System.getenv()
    private val config = Config.fromEnv(
        env + ("DB_URL" to (env["TEST_DB_URL"] ?: "jdbc:postgresql://localhost:5432/darniya_test")),
    ).copy(seedDemo = false, authAttemptsPerMinute = 1000)
    private lateinit var db: Db

    @BeforeTest
    fun prepare() {
        db = Db(config.dbUrl, config.dbUser, config.dbPassword)
        db.migrate()
        runBlocking { db.tx { exec("TRUNCATE users, reports CASCADE") } }
    }

    @AfterTest
    fun close() = db.close()

    private class Person(val client: HttpClient, val tokens: TokenPair) {
        val id get() = tokens.userId
        suspend fun get(path: String): HttpResponse = client.get("/v1$path") { bearerAuth(tokens.accessToken) }
        suspend fun post(path: String, body: Any = Unit): HttpResponse = client.post("/v1$path") {
            bearerAuth(tokens.accessToken)
            if (body != Unit) { contentType(ContentType.Application.Json); setBody(body) }
        }
    }

    private fun scenario(config: Config = this.config, block: suspend (HttpClient) -> Unit) = testApplication {
        application { api(config, db) }
        block(createClient { install(ContentNegotiation) { json() }; install(WebSockets) })
    }

    private suspend fun HttpClient.json(path: String, body: Any) =
        post("/v1$path") { contentType(ContentType.Application.Json); setBody(body) }

    private suspend fun HttpClient.join(name: String, gender: String): Person {
        val response = json("/auth/register", RegisterRequest("$name@test.invalid", PASSWORD, sampleProfile(name, gender)))
        assertEquals(HttpStatusCode.Created, response.status)
        return Person(this, response.body())
    }

    private suspend fun match(a: Person, b: Person): String {
        assertEquals("pending", a.post("/interests", InterestRequest(b.id, "Bonjour")).body<InterestResult>().status)
        val received = b.get("/interests").body<Interests>().received.single()
        return b.post("/interests/${received.id}/accept").body<InterestResult>().conversationId!!
    }

    private suspend fun HttpResponse.code() = body<ErrorBody>().code

    @Test
    fun `inscription refusee aux mineurs et aux adresses deja prises`() = scenario { client ->
        val minor = sampleProfile("Mineur", "male").copy(birthDate = LocalDate.now().minusYears(17).toString())
        assertEquals("underage", client.json("/auth/register", RegisterRequest("m@test.invalid", PASSWORD, minor)).code())
        client.join("sara", "female")
        val again = client.json("/auth/register", RegisterRequest("SARA@test.invalid", PASSWORD, sampleProfile("X", "female")))
        assertEquals(HttpStatusCode.Conflict, again.status)
    }

    @Test
    fun `connexion donne la meme erreur pour adresse inconnue et mauvais mot de passe`() = scenario { client ->
        client.join("sara", "female")
        val wrong = client.json("/auth/login", LoginRequest("sara@test.invalid", "mauvais-mot-de-passe"))
        val unknown = client.json("/auth/login", LoginRequest("inconnu@test.invalid", "mauvais-mot-de-passe"))
        assertEquals(wrong.status to wrong.code(), unknown.status to unknown.code())
        assertEquals(HttpStatusCode.OK, client.json("/auth/login", LoginRequest("Sara@Test.invalid", PASSWORD)).status)
    }

    @Test
    fun `trop de tentatives de connexion sont bloquees`() = scenario(config.copy(authAttemptsPerMinute = 3)) { client ->
        val statuses = List(4) { client.json("/auth/login", LoginRequest("x@test.invalid", "mauvais")).status }
        assertEquals(HttpStatusCode.TooManyRequests, statuses.last())
        assertEquals(HttpStatusCode.Unauthorized, statuses.first())
    }

    @Test
    fun `reutiliser un jeton de renouvellement revoque toute la session`() = scenario { client ->
        val first = client.join("sara", "female").tokens
        val second = client.json("/auth/refresh", RefreshRequest(first.refreshToken)).body<TokenPair>()
        assertEquals(HttpStatusCode.Unauthorized, client.json("/auth/refresh", RefreshRequest(first.refreshToken)).status)
        assertEquals(HttpStatusCode.Unauthorized, client.json("/auth/refresh", RefreshRequest(second.refreshToken)).status)
    }

    @Test
    fun `le nom de famille reste masque jusqu'a l'accord mutuel`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val raw = omar.get("/discover").body<List<Suggestion>>().single()
        assertNull(raw.profile.lastName)
        assertEquals(100, raw.compatibility.score)
        omar.post("/interests", InterestRequest(sara.id))
        assertNull(sara.get("/interests").body<Interests>().received.single().profile.lastName)
        val request = sara.get("/interests").body<Interests>().received.single()
        sara.post("/interests/${request.id}/accept")
        assertEquals("Test", omar.get("/conversations").body<List<Conversation>>().single().profile.lastName)
    }

    @Test
    fun `les suggestions respectent age, ville, visibilite et demandes deja faites`() = scenario { client ->
        val omar = client.join("omar", "male")
        val sara = client.join("sara", "female")
        client.join("ali", "male")
        assertEquals(listOf(sara.id), omar.get("/discover").body<List<Suggestion>>().map { it.profile.id })
        assertTrue(omar.get("/discover?city=Agadir").body<List<Suggestion>>().isEmpty())
        assertEquals(1, omar.get("/discover?city=casablanca").body<List<Suggestion>>().size)
        val age = Rules.age(LocalDate.parse("1996-04-02"))
        assertEquals(1, omar.get("/discover?minAge=$age&maxAge=$age").body<List<Suggestion>>().size)
        assertTrue(omar.get("/discover?minAge=${age + 1}").body<List<Suggestion>>().isEmpty())
        assertTrue(omar.get("/discover?maxAge=${age - 1}").body<List<Suggestion>>().isEmpty())
        client.put("/v1/me") {
            bearerAuth(sara.tokens.accessToken); contentType(ContentType.Application.Json)
            setBody(sampleProfile("sara", "female").copy(visible = false))
        }
        assertTrue(omar.get("/discover").body<List<Suggestion>>().isEmpty())
    }

    @Test
    fun `deux demandes croisees au meme instant creent une seule conversation`() = scenario { client ->
        repeat(5) { round ->
            val a = client.join("a$round", "male")
            val b = client.join("b$round", "female")
            val results = coroutineScope {
                listOf(async { a.post("/interests", InterestRequest(b.id)) }, async { b.post("/interests", InterestRequest(a.id)) }).awaitAll()
            }.map { it.body<InterestResult>().status }
            assertEquals(setOf("pending", "accepted"), results.toSet())
            assertEquals(1, a.get("/conversations").body<List<Conversation>>().size)
        }
    }

    @Test
    fun `seule la personne qui recoit la demande peut l'accepter`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        omar.post("/interests", InterestRequest(sara.id))
        val id = sara.get("/interests").body<Interests>().received.single().id
        assertEquals(HttpStatusCode.NotFound, omar.post("/interests/$id/accept").status)
        assertEquals("declined", sara.post("/interests/$id/decline").body<InterestResult>().status)
        assertEquals(HttpStatusCode.NotFound, sara.post("/interests/$id/accept").status)
    }

    @Test
    fun `renvoyer le meme message ne cree pas de doublon`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val chat = match(omar, sara)
        val message = SendMessage(UUID.randomUUID().toString(), "Bonjour Sara")
        val sent = List(2) { omar.post("/conversations/$chat/messages", message).body<Message>() }
        assertEquals(sent[0], sent[1])
        assertEquals(1, sara.get("/conversations").body<List<Conversation>>().single().unread)
        sara.post("/conversations/$chat/read")
        assertEquals(0, sara.get("/conversations").body<List<Conversation>>().single().unread)
    }

    @Test
    fun `l'historique se pagine sans trou ni doublon`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val chat = match(omar, sara)
        repeat(5) { omar.post("/conversations/$chat/messages", SendMessage(UUID.randomUUID().toString(), "m$it")) }
        val newest = sara.get("/conversations/$chat/messages?limit=2").body<List<Message>>()
        omar.post("/conversations/$chat/messages", SendMessage(UUID.randomUUID().toString(), "nouveau"))
        val older = sara.get("/conversations/$chat/messages?limit=10&before=${newest.last().id}").body<List<Message>>()
        assertEquals(listOf("m4", "m3", "m2", "m1", "m0"), (newest + older).map { it.body })
    }

    @Test
    fun `une personne exterieure ne peut ni lire ni ecrire dans une conversation`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val intrus = client.join("intrus", "male")
        val chat = match(omar, sara)
        assertEquals(HttpStatusCode.NotFound, intrus.get("/conversations/$chat/messages").status)
        assertEquals(HttpStatusCode.NotFound, intrus.post("/conversations/$chat/messages", SendMessage(UUID.randomUUID().toString(), "x")).status)
        assertEquals(HttpStatusCode.Unauthorized, client.get("/v1/conversations").status)
    }

    @Test
    fun `les messages sont chiffres dans la base`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        omar.post("/conversations/${match(omar, sara)}/messages", SendMessage(UUID.randomUUID().toString(), "texte-secret"))
        val stored = db.tx { query("SELECT body_encrypted FROM messages") { it.getBytes(1) } }.single()
        assertFalse("texte-secret" in stored.decodeToString())
    }

    @Test
    fun `bloquer coupe la conversation et masque les profils des deux cotes`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val chat = match(omar, sara)
        assertEquals(HttpStatusCode.NoContent, sara.post("/reports", ReportRequest(omar.id, "disrespect")).status)
        assertEquals(HttpStatusCode.NoContent, sara.post("/blocks", TargetRequest(omar.id)).status)
        assertEquals(HttpStatusCode.NotFound, omar.post("/conversations/$chat/messages", SendMessage(UUID.randomUUID().toString(), "x")).status)
        for (person in listOf(sara, omar)) {
            assertTrue(person.get("/conversations").body<List<Conversation>>().isEmpty())
            assertTrue(person.get("/interests").body<Interests>().sent.isEmpty())
        }
    }

    @Test
    fun `supprimer son compte efface les donnees et invalide le jeton`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        sara.post("/conversations/${match(omar, sara)}/messages", SendMessage(UUID.randomUUID().toString(), "x"))
        assertEquals(1, sara.get("/me/export").body<Export>().messagesSent.size)
        assertEquals(HttpStatusCode.Forbidden, sara.post("/me/delete", PasswordRequest("mauvais")).status)
        assertEquals(HttpStatusCode.NoContent, sara.post("/me/delete", PasswordRequest(PASSWORD)).status)
        assertEquals(HttpStatusCode.Unauthorized, sara.get("/me").status)
        assertTrue(omar.get("/conversations").body<List<Conversation>>().isEmpty())
        assertEquals(0, db.tx { query("SELECT count(*) FROM messages") { it.getInt(1) } }.single())
    }

    @Test
    fun `le temps reel livre les messages et refuse un jeton invalide`() = scenario { client ->
        val sara = client.join("sara", "female")
        val omar = client.join("omar", "male")
        val chat = match(omar, sara)
        suspend fun connect(token: String) = client.webSocketSession("/v1/live").also { it.send(Frame.Text(token)) }

        val session = connect(sara.tokens.accessToken)
        withTimeout(5000) {
            assertTrue("ready" in (session.incoming.receive() as Frame.Text).readText())
            omar.post("/conversations/$chat/messages", SendMessage(UUID.randomUUID().toString(), "Salam"))
            val event = Json.decodeFromString<Event>((session.incoming.receive() as Frame.Text).readText())
            assertEquals("message" to "Salam", event.type to event.message?.body)
            assertTrue(connect("faux").incoming.receiveCatching().isClosed)
        }
    }

    @Test
    fun `les profils fictifs sont marques et ne sont crees qu'une fois`() = scenario(config.copy(seedDemo = true)) { client ->
        val omar = client.join("omar", "male")
        val count = db.tx { query("SELECT count(*) FROM profiles WHERE is_demo") { it.getInt(1) } }.single()
        DemoSeed(db, Accounts(db, Tokens(config.jwtSecret))).run()
        assertEquals(count, db.tx { query("SELECT count(*) FROM profiles WHERE is_demo") { it.getInt(1) } }.single())
        assertTrue(omar.get("/discover").body<List<Suggestion>>().let { it.isNotEmpty() && it.all { s -> s.profile.isDemo } })
    }

    private companion object { const val PASSWORD = "motdepasse-test" }
}
