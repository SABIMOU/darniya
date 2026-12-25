package ma.darniya.api

import java.time.LocalDate

/** Profils entièrement fictifs, marqués `is_demo` et signalés comme tels dans l'application. */
class DemoSeed(private val db: Db, private val accounts: Accounts) {

    suspend fun run() {
        if (db.tx { query("SELECT 1 FROM profiles WHERE is_demo LIMIT 1") { true }.isNotEmpty() }) return
        PEOPLE.forEach { accounts.register(RegisterRequest("${it.firstName.lowercase()}@demo.invalid", PASSWORD, it), demo = true) }
    }

    companion object {
        /** Mot de passe public des comptes fictifs. Config interdit ce jeu de données en production. */
        const val PASSWORD = "demo-darniya"

        private fun born(age: Int, month: Int) = LocalDate.now().minusYears(age + 1L).withDayOfMonth(12).withMonth(month).toString()

        private val PEOPLE = listOf(
            ProfileInput("Salma", "Exemple", "female", born(28, 3), "Casablanca", "single", "Architecte d'intérieur",
                "J'aime les vieilles maisons, les longues tablées du vendredi et les gens qui tiennent parole.",
                "one_year", "yes", false, listOf("family", "communication", "simplicity")),
            ProfileInput("Imane", "Exemple", "female", born(31, 9), "Rabat", "single", "Professeure de physique",
                "Curieuse et calme. Je cherche quelqu'un avec qui discuter vraiment, même quand on n'est pas d'accord.",
                "one_year", "open", true, listOf("education", "communication", "travel")),
            ProfileInput("Hajar", "Exemple", "female", born(26, 6), "Marrakech", "single", "Pharmacienne",
                "Randonnée dans l'Atlas dès que possible. La famille compte beaucoup pour moi.",
                "two_years", "yes", true, listOf("family", "ambition", "generosity")),
            ProfileInput("Kenza", "Exemple", "female", born(34, 1), "Casablanca", "divorced", "Responsable logistique",
                "Maman d'une fille de six ans. Je préfère les choses claires dès le début.",
                "six_months", "open", false, listOf("stability", "family", "communication")),
            ProfileInput("Adam", "Exemple", "male", born(32, 5), "Casablanca", "single", "Ingénieur en énergie",
                "Je cuisine mieux le tajine que je ne chante. Je veux construire un foyer serein.",
                "one_year", "yes", false, listOf("family", "stability", "communication")),
            ProfileInput("Yassir", "Exemple", "male", born(29, 11), "Fès", "single", "Artisan ébéniste",
                "J'ai repris l'atelier de mon grand-père. Patient, un peu têtu, toujours ponctuel.",
                "two_years", "yes", true, listOf("simplicity", "family", "generosity")),
            ProfileInput("Reda", "Exemple", "male", born(36, 8), "Tanger", "widowed", "Médecin généraliste",
                "J'avance doucement et sincèrement. La mer, les livres et les conversations sans téléphone.",
                "one_year", "open", true, listOf("education", "communication", "stability")),
        )
    }
}
