package ma.darniya.api

import java.time.LocalDate
import java.time.Period
import java.time.format.DateTimeParseException

/** Règles de validation. Le serveur les applique toujours, même si l'application les vérifie déjà. */
object Rules {
    const val MIN_AGE = 18
    const val MAX_MESSAGE = 2000
    const val MAX_NOTE = 300
    val PRIORITIES = setOf("family", "education", "stability", "generosity", "communication", "ambition", "simplicity", "travel")
    val REPORT_REASONS = setOf("fake", "disrespect", "money", "other")
    private val HORIZONS = setOf("six_months", "one_year", "two_years")
    private val CHILDREN = setOf("yes", "no", "open")
    private val MARITAL = setOf("single", "divorced", "widowed")
    private val EMAIL = Regex("""^[^@\s]+@[^@\s]+\.[^@\s]{2,}$""")

    fun email(raw: String): String = raw.trim().lowercase().also {
        if (it.length > 254 || !EMAIL.matches(it)) invalid("email_invalid")
    }

    fun password(raw: String) {
        if (raw.length !in 10..128) invalid("password_length")
    }

    fun age(birthDate: LocalDate, today: LocalDate = LocalDate.now()): Int = Period.between(birthDate, today).years

    fun birthDate(raw: String, today: LocalDate = LocalDate.now()): LocalDate {
        val date = try { LocalDate.parse(raw) } catch (_: DateTimeParseException) { invalid("birth_date_invalid") }
        val age = age(date, today)
        if (age < MIN_AGE) invalid("underage")
        if (age > 100) invalid("birth_date_invalid")
        return date
    }

    fun profile(p: ProfileInput): ProfileInput {
        birthDate(p.birthDate)
        fun text(value: String, range: IntRange, code: String) = value.trim().also { if (it.length !in range) invalid(code) }
        if (p.gender !in setOf("female", "male")) invalid("gender_invalid")
        if (p.maritalStatus !in MARITAL) invalid("marital_status_invalid")
        if (p.horizon !in HORIZONS) invalid("horizon_invalid")
        if (p.children !in CHILDREN) invalid("children_invalid")
        val priorities = p.priorities.distinct()
        if (priorities.size > 3 || !PRIORITIES.containsAll(priorities)) invalid("priorities_invalid")
        return p.copy(
            firstName = text(p.firstName, 1..50, "first_name_invalid"),
            lastName = text(p.lastName, 1..50, "last_name_invalid"),
            city = text(p.city, 1..60, "city_invalid"),
            profession = text(p.profession, 0..80, "profession_invalid"),
            bio = text(p.bio, 0..600, "bio_invalid"),
            priorities = priorities,
        )
    }
}

/**
 * Score de compatibilité sur 100, volontairement simple et explicable : chaque point gagné
 * correspond à une raison affichée. Il trie les suggestions, il n'exclut personne.
 */
object Matching {
    fun compare(me: ProfileInput, other: ProfileInput, today: LocalDate = LocalDate.now()): Compatibility {
        var score = 0
        val reasons = mutableListOf<String>()
        fun add(points: Int, reason: String) { score += points; reasons += reason }

        if (me.horizon == other.horizon) add(30, "same_horizon")

        when {
            me.children == other.children -> add(25, "same_children")
            "open" in listOf(me.children, other.children) -> add(12, "children_open")
        }

        val shared = me.priorities.intersect(other.priorities.toSet()).size
        if (shared > 0) add(shared.coerceAtMost(3) * 8, "shared_priorities")

        when {
            me.city.equals(other.city, ignoreCase = true) -> add(11, "same_city")
            me.canRelocate || other.canRelocate -> add(6, "can_relocate")
        }

        val gap = kotlin.math.abs(
            Rules.age(LocalDate.parse(me.birthDate), today) - Rules.age(LocalDate.parse(other.birthDate), today),
        )
        if (gap <= 5) add(10, "close_age")

        return Compatibility(score, reasons)
    }
}
