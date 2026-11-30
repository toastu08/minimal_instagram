package com.example.minimal_instagram

import org.junit.Assert.assertEquals
import org.junit.Test

// Unit tests for the notification classifier. Pure JVM, no device.
//
// Each case mirrors a notification captured in the spike (PROGRESS.md §21).

class NotificationClassifierTest {

    private fun kind(
        channelId: String? = null,
        category: String? = null,
        pushCategory: String? = null,
        isGroupSummary: Boolean = false,
    ) = NotificationClassifier.kind(
        NotificationClassifier.Input(
            channelId = channelId,
            category = category,
            pushCategory = pushCategory,
            isGroupSummary = isGroupSummary,
        ),
    )

    @Test
    fun dmTextMessageIsKept() {
        assertEquals(
            NotificationClassifier.Kind.MESSAGE,
            kind(channelId = "ig_direct", category = "msg", pushCategory = "direct_v2_text"),
        )
    }

    @Test
    fun dmUserReactionIsDropped() {
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_direct", category = "msg", pushCategory = "direct_v2_user_reaction"),
        )
    }

    @Test
    fun dmEmojiReactionIsDropped() {
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_direct", category = "msg", pushCategory = "direct_v2_reaction"),
        )
    }

    @Test
    fun unknownDirectCategoryIsKeptAsMessage() {
        // A future message sub-type (voice, media share, …) must not be dropped.
        assertEquals(
            NotificationClassifier.Kind.MESSAGE,
            kind(channelId = "ig_direct", category = "msg", pushCategory = "direct_v2_voice_media"),
        )
    }

    @Test
    fun callsAreKept() {
        assertEquals(
            NotificationClassifier.Kind.CALL,
            kind(channelId = "ig_direct_video_chat", category = "call"),
        )
        assertEquals(
            NotificationClassifier.Kind.CALL,
            kind(category = "call"),
        )
    }

    @Test
    fun likesFollowsAndCommentsAreDropped() {
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_likes", pushCategory = "post_like"),
        )
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_highlights", pushCategory = "user_followed"),
        )
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_heads_up_comments", pushCategory = "comment"),
        )
    }

    @Test
    fun engagementByCategoryAloneIsDropped() {
        // The channel may not be present (e.g. an older Instagram build); the
        // push category alone is still a confident drop.
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(pushCategory = "post_like"),
        )
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(pushCategory = "user_followed"),
        )
    }

    @Test
    fun groupSummaryIsDropped() {
        assertEquals(
            NotificationClassifier.Kind.DROP,
            kind(channelId = "ig_likes", isGroupSummary = true),
        )
    }

    @Test
    fun unknownIsKeptFailOpen() {
        // A channel and category we have never seen must be kept, not dropped.
        assertEquals(
            NotificationClassifier.Kind.MESSAGE,
            kind(channelId = "ig_some_new_channel"),
        )
    }
}
