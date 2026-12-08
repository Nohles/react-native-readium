import type { AudiobookSessionState } from '../interfaces';
import { withPublication } from '../utils/withPublication';

const publication = { title: 'Book', identifier: 'urn:book' };

function state(
  status: AudiobookSessionState['status'],
  overrides: Partial<AudiobookSessionState> = {}
): AudiobookSessionState {
  return {
    status,
    position: 0,
    duration: 60,
    rate: 1,
    volume: 1,
    ...overrides,
  };
}

it('keeps the last publication, as the same object, when native leaves it out', () => {
  const ready = state('ready', { publication });
  const tick = withPublication(state('playing', { position: 1 }), ready);
  expect(tick.publication).toBe(publication);
  expect(tick.position).toBe(1);
  expect(
    withPublication(state('playing', { position: 2 }), tick).publication
  ).toBe(publication);
});

it('takes a new publication when native sends one', () => {
  const next = { title: 'Other', identifier: 'urn:other' };
  expect(
    withPublication(
      state('ready', { publication: next }),
      state('playing', { publication })
    ).publication
  ).toBe(next);
});

it('clears the publication when the session goes idle', () => {
  expect(
    withPublication(state('idle'), state('playing', { publication }))
      .publication
  ).toBeUndefined();
});

it('returns the reported state unchanged when there is nothing to fill in', () => {
  const next = state('loading');
  expect(withPublication(next, state('idle'))).toBe(next);
});
