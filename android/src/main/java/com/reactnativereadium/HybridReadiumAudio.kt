package com.margelo.nitro.reactnativereadium

import androidx.annotation.Keep
import com.reactnativereadium.audio.AudiobookSession
import com.reactnativereadium.utils.nitroBookmarkToReadium
import com.reactnativereadium.utils.nitroLocatorToReadium
import com.reactnativereadium.utils.readiumBookmarkToNitro
import com.reactnativereadium.utils.toNitroSessionState
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.readium.r2.shared.publication.Publication

/**
 * Android implementation of the `ReadiumAudio` Nitro spec. A thin delegate to
 * the persistent [AudiobookSession], mirroring iOS `HybridReadiumAudio.swift`.
 */
// Constructed by generated C++ JNI code.
@Keep
class HybridReadiumAudio : HybridReadiumAudioSpec() {

  private companion object {
    const val TAG = "HybridReadiumAudio"
  }

  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
  private var observeJob: Job? = null

  override var onStateChange: ((state: AudiobookSessionState) -> Unit)? = null
    set(value) {
      field = value
      observeJob?.cancel()
      observeJob = null
      android.util.Log.i(TAG, "onStateChange ${if (value == null) "cleared" else "attached"}")
      if (value != null) {
        // Collecting the StateFlow replays the current state immediately,
        // matching iOS `AudiobookSession.onStateChange` didSet semantics.
        observeJob = scope.launch {
          // The publication this collector last sent. Playback ticks arrive
          // twice a second and its metadata is the largest part of them, so it
          // is converted and sent only when it changes; `ReadiumAudio` on the
          // JS side keeps the last one it received.
          var sentPublication: Publication? = null
          AudiobookSession.state.collect { sessionState ->
            // The conversion and the JS callback are both outside this file's
            // control, and an exception in either silently kills the collector —
            // after which the host never sees another state and reports a plain
            // timeout. Isolated here so the reason is visible.
            val includePublication = sessionState.publication !== sentPublication
            val nitro = try {
              sessionState.toNitroSessionState(includePublication)
            } catch (error: Throwable) {
              android.util.Log.e(TAG, "state conversion threw: $error")
              return@collect
            }
            sentPublication = sessionState.publication
            android.util.Log.i(TAG, "emitting ${nitro.status}")
            try {
              value(nitro)
            } catch (error: Throwable) {
              android.util.Log.e(TAG, "onStateChange callback threw: $error")
            }
          }
        }
      }
    }

  override var onBookmarkChange: ((event: AudiobookBookmarkChangeEvent) -> Unit)? = null
    set(value) {
      field = value
      AudiobookSession.setBookmarkListener(
        if (value == null) {
          null
        } else { type, bookmark ->
          value(
            AudiobookBookmarkChangeEvent(
              type = type,
              bookmark = readiumBookmarkToNitro(bookmark)
            )
          )
        }
      )
    }

  override fun open(file: ReadiumFile) {
    AudiobookSession.open(
      fileUrl = file.url,
      initialLocator = file.initialLocation?.let { nitroLocatorToReadium(it) }
    )
  }

  override fun play() { AudiobookSession.play() }
  override fun pause() { AudiobookSession.pause() }
  override fun seekTo(position: Double) { AudiobookSession.seekTo(position) }
  override fun goForward() { AudiobookSession.goForward() }
  override fun goBackward() { AudiobookSession.goBackward() }
  override fun setPlaybackRate(rate: Double) { AudiobookSession.setPlaybackRate(rate) }
  override fun setVolume(volume: Double) { AudiobookSession.setVolume(volume) }
  override fun setNowPlayingInfoEnabled(enabled: Boolean) {
    AudiobookSession.isNowPlayingInfoEnabled = enabled
  }
  override fun setNowPlayingMetadataEnabled(enabled: Boolean) {
    AudiobookSession.isNowPlayingMetadataEnabled = enabled
  }
  override fun setNowPlayingMetadata(metadata: NowPlayingMetadata?) {
    AudiobookSession.setNowPlayingMetadata(
      metadata?.let {
        AudiobookSession.NowPlayingMetadata(
          title = it.title,
          artist = it.artist,
          albumTitle = it.albumTitle,
          artworkUrl = it.artworkUrl,
          defaultPlaybackRate = it.defaultPlaybackRate
        )
      }
    )
  }
  override fun setSleepTimer(seconds: Double?) { AudiobookSession.setSleepTimer(seconds) }
  override fun close() { AudiobookSession.close() }

  override fun setBookmarks(bookmarks: Array<AudiobookBookmark>) {
    AudiobookSession.setBookmarks(bookmarks.mapNotNull(::nitroBookmarkToReadium))
  }

  override fun addBookmark(position: Double, note: String?) {
    AudiobookSession.addBookmark(UUID.randomUUID().toString(), position, note)
  }

  override fun updateBookmark(id: String, note: String?) {
    AudiobookSession.updateBookmark(id, note)
  }

  override fun removeBookmark(id: String) {
    AudiobookSession.removeBookmark(id)
  }
}
