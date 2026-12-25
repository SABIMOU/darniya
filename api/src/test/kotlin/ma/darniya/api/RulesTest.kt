package ma.darniya.api

import java.time.LocalDate
import java.util.UUID
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFails
import kotlin.test.assertFailsWith

class RulesTest {
    private val today = LocalDate.of(2026, 6, 15)

    @Test
    fun `la majorite est acquise le jour des 18 ans et pas la veille`() {
        assertEquals(LocalDate.of(2008, 6, 15), Rules.birthDate("2008-06-15", today))
        assertEquals("underage", assertFailsWith<ApiException> { Rules.birthDate("2008-06-16", today) }.code)
    }

    @Test
    fun `un accord complet donne 100 et chaque raison est listee`() {
        val a = sampleProfile("A", "male")
        val result = Matching.compare(a, a.copy(gender = "female"), today)
        assertEquals(100, result.score)
        assertEquals(listOf("same_horizon", "same_children", "shared_priorities", "same_city", "close_age"), result.reasons)
    }

    @Test
    fun `aucun point commun donne 0`() {
        val a = sampleProfile("A", "male")
        val b = a.copy(horizon = "two_years", children = "no", priorities = listOf("travel"), city = "Fès", birthDate = "1970-01-01")
        assertEquals(Compatibility(0, emptyList()), Matching.compare(a, b, today))
    }

    @Test
    fun `un message chiffre ne se lit que dans sa conversation`() {
        val cipher = MessageCipher(ByteArray(32) { 7 })
        val conversation = UUID.randomUUID()
        val data = cipher.encrypt("salam", conversation)
        assertEquals("salam", cipher.decrypt(data, conversation))
        assertFails { cipher.decrypt(data, UUID.randomUUID()) }
    }

    @Test
    fun `la production refuse de demarrer sans secret ou avec des profils fictifs`() {
        assertFails { Config.fromEnv(mapOf("APP_ENV" to "production")) }
        val secrets = mapOf(
            "APP_ENV" to "production", "DB_PASSWORD" to "x", "JWT_SECRET" to "x".repeat(32),
            "MESSAGE_KEY" to java.util.Base64.getEncoder().encodeToString(ByteArray(32)),
        )
        Config.fromEnv(secrets)
        assertFails { Config.fromEnv(secrets + ("DEMO_SEED" to "true")) }
    }
}
