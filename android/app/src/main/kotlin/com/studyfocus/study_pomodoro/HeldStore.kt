package com.studyfocus.study_pomodoro

import android.app.PendingIntent
import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap

data class HeldItem(
    val id: String,
    val key: String,
    val packageName: String,
    val appName: String,
    val title: String,
    val text: String,
    val postedAt: Long,
    val heldAt: Long,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("id", id)
        .put("key", key)
        .put("package", packageName)
        .put("appName", appName)
        .put("title", title)
        .put("text", text)
        .put("postedAt", postedAt)
        .put("heldAt", heldAt)

    fun toMap(canOpen: Boolean): Map<String, Any> = mapOf(
        "id" to id,
        "package" to packageName,
        "appName" to appName,
        "title" to title,
        "text" to text,
        "postedAt" to postedAt,
        "canOpen" to canOpen,
    )

    companion object {
        fun fromJson(o: JSONObject) = HeldItem(
            id = o.getString("id"),
            key = o.optString("key"),
            packageName = o.getString("package"),
            appName = o.optString("appName"),
            title = o.optString("title"),
            text = o.optString("text"),
            postedAt = o.optLong("postedAt"),
            heldAt = o.optLong("heldAt"),
        )
    }
}

/**
 * Notifications held back while blocking was on, newest first.
 *
 * The text is kept in a private file (at most 500 items, 7 days). The original
 * tap actions (PendingIntents) can't be saved to disk, so they live in memory
 * only: "Open" jumps to the exact chat/post until this app's process restarts.
 */
object HeldStore {
    private const val FILE = "held_notifications.json"
    private const val MAX_ITEMS = 500
    private const val MAX_AGE_MS = 7L * 24 * 60 * 60 * 1000

    private val intents = ConcurrentHashMap<String, PendingIntent>()
    private var cache: MutableList<HeldItem>? = null

    @Synchronized
    fun add(
        ctx: Context,
        key: String,
        packageName: String,
        appName: String,
        title: String,
        text: String,
        postedAt: Long,
        contentIntent: PendingIntent?,
    ) {
        val items = load(ctx)
        // An app updating the same notification replaces the earlier copy.
        val existing = items.indexOfFirst { it.key == key }
        val id = if (existing >= 0) items.removeAt(existing).id else UUID.randomUUID().toString()
        items.add(
            0,
            HeldItem(id, key, packageName, appName, title.take(300), text.take(1000), postedAt, System.currentTimeMillis()),
        )
        if (contentIntent != null) intents[id] = contentIntent else intents.remove(id)
        save(ctx, items)
    }

    @Synchronized
    fun all(ctx: Context): List<HeldItem> = load(ctx).toList()

    @Synchronized
    fun count(ctx: Context): Int = load(ctx).size

    @Synchronized
    fun get(ctx: Context, id: String): HeldItem? = load(ctx).firstOrNull { it.id == id }

    @Synchronized
    fun heldSince(ctx: Context, since: Long): List<HeldItem> = load(ctx).filter { it.heldAt >= since }

    @Synchronized
    fun remove(ctx: Context, id: String) {
        val items = load(ctx)
        if (items.removeAll { it.id == id }) save(ctx, items)
        intents.remove(id)
    }

    @Synchronized
    fun clear(ctx: Context) {
        intents.clear()
        save(ctx, mutableListOf())
    }

    fun intent(id: String): PendingIntent? = intents[id]

    private fun load(ctx: Context): MutableList<HeldItem> {
        val items = cache ?: readFile(ctx).also { cache = it }
        prune(items)
        return items
    }

    private fun readFile(ctx: Context): MutableList<HeldItem> {
        val items = mutableListOf<HeldItem>()
        val file = File(ctx.filesDir, FILE)
        if (!file.exists()) return items
        runCatching {
            val arr = JSONArray(file.readText())
            for (i in 0 until arr.length()) {
                runCatching { items += HeldItem.fromJson(arr.getJSONObject(i)) }
            }
        }
        return items
    }

    private fun prune(items: MutableList<HeldItem>) {
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        items.removeAll { item -> (item.heldAt < cutoff).also { old -> if (old) intents.remove(item.id) } }
        while (items.size > MAX_ITEMS) intents.remove(items.removeAt(items.size - 1).id)
    }

    private fun save(ctx: Context, items: MutableList<HeldItem>) {
        cache = items
        val arr = JSONArray()
        items.forEach { arr.put(it.toJson()) }
        val file = File(ctx.filesDir, FILE)
        val tmp = File(ctx.filesDir, "$FILE.tmp")
        tmp.writeText(arr.toString())
        if (!tmp.renameTo(file)) {
            file.writeText(arr.toString())
            tmp.delete()
        }
    }
}
