package com.example.minimal_instagram

// Pure classification of an Instagram notification into "message", "call" or
// "drop". No Android imports, so it can be unit-tested on the JVM without a
// device.
//
// The discriminator comes from the spike (PROGRESS.md §21): Instagram posts
// direct messages and message reactions on channel `ig_direct`, calls on
// `ig_direct_video_chat`, and engagement (likes / follows / comments) on
// `ig_likes` / `ig_highlights` / `ig_heads_up_comments` with a `push_category`
// extra. The classifier fails open: anything it does not recognise as
// engagement is kept, because silently dropping a real message is the harmful
// failure, while showing a stray engagement notice is merely noisy.

object NotificationClassifier {
    enum class Kind { MESSAGE, CALL, DROP }

    /** The fields the service extracts from a posted notification. */
    data class Input(
        val channelId: String?,
        val category: String?,
        val pushCategory: String?,
        val isGroupSummary: Boolean,
    )

    private val dropChannels =
        setOf("ig_likes", "ig_highlights", "ig_heads_up_comments")
    private val dropCategories = setOf("user_followed", "post_like", "comment")

    fun kind(input: Input): Kind {
        // A group summary is a synthetic rollup of engagement, never a message.
        if (input.isGroupSummary) return Kind.DROP

        if (input.category == "call" || input.channelId == "ig_direct_video_chat") {
            return Kind.CALL
        }

        if (input.channelId == "ig_direct") {
            // Inside the DM channel, "liked your message" and emoji reactions
            // are engagement, everything else is a message (or, for an unseen
            // request, still a message under fail-open).
            return if (isReaction(input.pushCategory)) Kind.DROP else Kind.MESSAGE
        }

        if (input.channelId in dropChannels || input.pushCategory in dropCategories) {
            return Kind.DROP
        }

        // Fail open: any channel or category we have not seen is kept.
        return Kind.MESSAGE
    }

    private fun isReaction(pushCategory: String?): Boolean =
        pushCategory != null &&
            pushCategory.startsWith("direct_v2_") &&
            pushCategory.contains("reaction")
}
