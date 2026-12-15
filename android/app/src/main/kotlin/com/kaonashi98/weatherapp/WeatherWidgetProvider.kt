package com.kaonashi98.weatherapp

import android.app.PendingIntent
import android.app.LocaleManager
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.edit
import java.util.Locale
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject
import kotlin.math.roundToInt
import kotlin.concurrent.thread

class WeatherWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_LOCALE_CHANGED) {
            repaint(context)
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            appWidgetManager.updateAppWidget(appWidgetId, buildViews(context))
        }
        if (appWidgetIds.isEmpty() || !automatic(context, null)) return
        val pending = goAsync() ?: return
        thread(name = "WeatherWidget") {
            try {
                refresh(context.applicationContext)
            } catch (_: Exception) {
                // Keep the last reading and timestamp on network or parsing errors.
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private const val PREFERENCES = "weather_widget"

        fun appLocale(context: Context): Locale {
            val selected = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .getString("languageOverride", null)
            // Read the first preference, not the first matching resource language.
            val preferred = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.getSystemService(LocaleManager::class.java)?.let { manager ->
                    manager.applicationLocales[0] ?: manager.systemLocales[0]
                }
            } else null
            val primary = selected ?: preferred?.language
                ?: android.content.res.Resources.getSystem().configuration.locales[0].language
            return if (primary == "it") Locale.ITALIAN else Locale.ENGLISH
        }

        fun setLanguage(context: Context, language: String?) {
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            prefs.edit { putString("languageOverride", language?.takeIf { it == "en" || it == "it" }) }
            repaint(context)
        }

        private fun condition(code: Int, en: Boolean): String? =
            when (code) {
                0 -> if (en) "Clear sky" else "Sereno"
                1 -> if (en) "Mainly clear" else "Prevalentemente sereno"
                2 -> if (en) "Partly cloudy" else "Parzialmente nuvoloso"
                3 -> if (en) "Overcast" else "Coperto"
                45 -> if (en) "Fog" else "Nebbia"
                48 -> if (en) "Rime fog" else "Nebbia con brina"
                51 -> if (en) "Light drizzle" else "Pioviggine debole"
                53 -> if (en) "Moderate drizzle" else "Pioviggine moderata"
                55 -> if (en) "Heavy drizzle" else "Pioviggine intensa"
                56 -> if (en) "Light freezing drizzle" else "Pioviggine gelata debole"
                57 -> if (en) "Heavy freezing drizzle" else "Pioviggine gelata intensa"
                61 -> if (en) "Light rain" else "Pioggia debole"
                63 -> if (en) "Moderate rain" else "Pioggia moderata"
                65 -> if (en) "Heavy rain" else "Pioggia forte"
                66 -> if (en) "Light freezing rain" else "Pioggia gelata debole"
                67 -> if (en) "Heavy freezing rain" else "Pioggia gelata forte"
                71 -> if (en) "Light snow" else "Neve debole"
                73 -> if (en) "Moderate snow" else "Neve moderata"
                75 -> if (en) "Heavy snow" else "Neve forte"
                77 -> if (en) "Snow grains" else "Granelli di neve"
                80 -> if (en) "Light rain showers" else "Rovesci deboli"
                81 -> if (en) "Moderate rain showers" else "Rovesci moderati"
                82 -> if (en) "Violent rain showers" else "Rovesci violenti"
                85 -> if (en) "Light snow showers" else "Rovesci di neve deboli"
                86 -> if (en) "Heavy snow showers" else "Rovesci di neve forti"
                95 -> if (en) "Thunderstorm" else "Temporale"
                96 -> if (en) "Thunderstorm with hail" else "Temporale con grandine"
                99 -> if (en) "Thunderstorm with heavy hail" else "Temporale con grandine forte"
                else -> null
            }

        @Synchronized
        fun automatic(context: Context, enabled: Boolean?): Boolean {
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            if (enabled != null) prefs.edit {
                putBoolean("automatic", enabled)
                putLong("revision", prefs.getLong("revision", 0) + 1)
            }
            return prefs.getBoolean("automatic", false)
        }

        private fun refresh(context: Context) {
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val revision = prefs.getLong("revision", 0)
            val lat = prefs.getString("latitude", null)?.toDoubleOrNull() ?: return
            val lon = prefs.getString("longitude", null)?.toDoubleOrNull() ?: return
            if (lat !in -90.0..90.0 || lon !in -180.0..180.0 || !automatic(context, null)) return
            val unit = prefs.getString("temperatureUnit", "°C")
            val scale = if (unit == "°F") "fahrenheit" else "celsius"
            val url = URL("https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon" +
                "&timezone=auto&temperature_unit=$scale&forecast_days=1" +
                "&current=temperature_2m,precipitation_probability,weather_code")
            val connection = url.openConnection() as HttpsURLConnection
            val data = try {
                connection.connectTimeout = 3000
                connection.readTimeout = 3500
                connection.instanceFollowRedirects = false
                if (connection.responseCode != 200) return
                JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
            } finally {
                connection.disconnect()
            }
            if (data.getJSONObject("current_units").getString("temperature_2m") != unit) return
            val current = data.getJSONObject("current")
            val temp = current.getDouble("temperature_2m")
            if (!temp.isFinite()) return
            val time = current.getString("time")
            if (time.length != 16 || time[10] != 'T') return
            val stamp = time.substring(8,10) + "/" + time.substring(5,7) + "/" +
                time.take(4) + " " + time.takeLast(5)
            val code = current.getInt("weather_code")
            if (condition(code, true) == null) return
            synchronized(this) {
                if (!automatic(context, null) || revision != prefs.getLong("revision", 0)) return
                prefs.edit {
                    putLong("revision", revision + 1)
                    // Match Dart round() for negative half degrees.
                    putInt("temperature", if (temp < 0) -(-temp).roundToInt() else temp.roundToInt())
                    putInt("weatherCode", code)
                    putInt("precipitationProbability", current.optInt("precipitation_probability", -1)
                        .takeIf { it in 0..100 } ?: -1)
                    putString("updatedAt", stamp)
                    putString("updatedAtCompact", stamp)
                }
                repaint(context)
            }
        }

        @Synchronized
        fun saveAndUpdate(context: Context, arguments: Any?) {
            val values = arguments as? Map<*, *> ?: return
            val temperature = values["temperature"] as? Number
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            prefs.edit {
                putLong("revision", prefs.getLong("revision", 0) + 1)
                putString("latitude", (values["latitude"] as? Number)?.toString())
                putString("longitude", (values["longitude"] as? Number)?.toString())
                putString(
                    "location",
                    values["location"] as? String ?: context.getString(R.string.app_name),
                )
                if (temperature == null) remove("temperature")
                else putInt("temperature", temperature.toInt())
                putString("temperatureUnit", values["temperatureUnit"] as? String ?: "°C")
                putString("description", values["description"] as? String ?: "")
                putString("city", values["city"] as? String)
                putInt("weatherCode", (values["weatherCode"] as? Number)?.toInt() ?: -1)
                putInt(
                    "precipitationProbability",
                    (values["precipitationProbability"] as? Number)?.toInt() ?: -1,
                )
                putString("updatedAt", values["updatedAt"] as? String ?: "")
                putString("updatedAtCompact", values["updatedAtCompact"] as? String)
                putString("languageCode", values["languageCode"] as? String ?: appLocale(context).language)
            }

            repaint(context)
        }

        private fun repaint(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, WeatherWidgetProvider::class.java)
            manager.getAppWidgetIds(component).forEach { appWidgetId ->
                manager.updateAppWidget(appWidgetId, buildViews(context))
            }
        }

        private fun buildViews(context: Context): RemoteViews {
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val storedLanguage = preferences.getString("languageCode", null)
            val languageCode = appLocale(context).language
            val localizedContext = localizedContext(context, languageCode)
            val savedLocation = preferences.getString("location", null)
            val location = if (storedLanguage == languageCode) savedLocation else
                preferences.getString("city", null) ?: savedLocation?.substringBefore(',')
            val hasTemperature = preferences.contains("temperature")
            val temperature = preferences.getInt("temperature", 0)
            val unit = preferences.getString("temperatureUnit", "°C") ?: "°C"
            val description = condition(preferences.getInt("weatherCode", -1), languageCode == "en")
                ?: preferences.getString("description", null)?.takeIf { storedLanguage == languageCode }
                ?: localizedContext.getString(R.string.widget_open_app_to_update)
            val precipitation = preferences.getInt("precipitationProbability", -1)
            val updatedAt = preferences.getString("updatedAt", "") ?: ""
            val compactUpdatedAt = preferences.getString("updatedAtCompact", null)
            val updateDescription = if (updatedAt.isBlank()) {
                localizedContext.getString(R.string.widget_open_app_to_update)
            } else {
                localizedContext.getString(R.string.widget_updated, updatedAt)
            }
            return RemoteViews(context.packageName, R.layout.weather_widget).apply {
                setTextViewText(R.id.widget_location, location ?: localizedContext.getString(R.string.app_name))
                setTextViewText(
                    R.id.widget_temperature,
                    if (hasTemperature) "$temperature$unit" else localizedContext.getString(
                        R.string.widget_temperature_unavailable,
                    ),
                )
                setTextViewText(R.id.widget_description, description)
                setViewVisibility(
                    R.id.widget_precipitation,
                    if (precipitation >= 0) View.VISIBLE else View.GONE,
                )
                setTextViewText(
                    R.id.widget_precipitation,
                    localizedContext.getString(
                        R.string.widget_precipitation_probability,
                        precipitation,
                    ),
                )
                setTextViewText(
                    R.id.widget_updated,
                    compactUpdatedAt?.takeIf(String::isNotBlank) ?: updateDescription,
                )
                setContentDescription(R.id.widget_updated, updateDescription)
                val intent = Intent(context, MainActivity::class.java)
                val pendingIntent = PendingIntent.getActivity(
                    context,
                    0,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                setOnClickPendingIntent(R.id.widget_root, pendingIntent)
            }
        }

        private fun localizedContext(context: Context, languageCode: String): Context {
            val configuration = Configuration(context.resources.configuration)
            configuration.setLocale(Locale.forLanguageTag(languageCode))
            return context.createConfigurationContext(configuration)
        }
    }
}
