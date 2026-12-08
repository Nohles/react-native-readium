import type { AudiobookSessionState } from '../specs/ReadiumAudio.nitro';

/**
 * Fills in the publication the native side left out.
 *
 * Playback reports arrive twice a second, and the publication's metadata
 * (every contributor, the description, subjects) is by far the largest part of
 * them. So native sends it only when it changes, and every state here carries
 * the last one it sent, as the same object, until the session goes idle.
 */
export function withPublication(
  next: AudiobookSessionState,
  previous: AudiobookSessionState
): AudiobookSessionState {
  if (
    next.publication !== undefined ||
    next.status === 'idle' ||
    previous.publication === undefined
  ) {
    return next;
  }
  return { ...next, publication: previous.publication };
}
