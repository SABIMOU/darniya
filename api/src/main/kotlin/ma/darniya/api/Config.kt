package ma.darniya.api

import java.util.Base64

data class Config(
    val port: Int,
    val dbUrl: String,
    val dbUser: String,
    val dbPassword: String,
    val jwtSecret: String,
    val messageKey: ByteArray,
    val production: Boolean,
    val seedDemo: Boolean,
    val allowedOrigins: List<String>,
    val authAttemptsPerMinute: Int = 10,
) {
    init {
        require(jwtSecret.length >= 32) { "JWT_SECRET doit contenir au moins 32 caractères" }
        require(messageKey.size == 32) { "MESSAGE_KEY doit représenter 32 octets en base64" }
        require(!(production && seedDemo)) { "Les profils fictifs sont interdits en production" }
    }

    companion object {
        private const val DEV_SECRET = "secret-de-developpement-a-ne-pas-deployer"

        fun fromEnv(env: Map<String, String> = System.getenv()): Config {
            val production = env["APP_ENV"] == "production"

            // En production, l'absence d'un secret arrête le démarrage au lieu d'utiliser une valeur connue.
            fun secret(name: String, devValue: String): String =
                env[name] ?: if (production) error("Variable $name manquante") else devValue

            return Config(
                port = env["PORT"]?.toInt() ?: 8080,
                dbUrl = env["DB_URL"] ?: "jdbc:postgresql://localhost:5432/darniya",
                dbUser = env["DB_USER"] ?: "darniya",
                dbPassword = secret("DB_PASSWORD", "darniya"),
                jwtSecret = secret("JWT_SECRET", DEV_SECRET),
                messageKey = Base64.getDecoder().decode(
                    secret("MESSAGE_KEY", Base64.getEncoder().encodeToString(ByteArray(32) { it.toByte() })),
                ),
                production = production,
                seedDemo = env["DEMO_SEED"] == "true",
                allowedOrigins = env["ALLOWED_ORIGINS"]?.split(",")?.filter { it.isNotBlank() }.orEmpty(),
            )
        }
    }
}
