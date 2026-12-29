import { buildLinkTree } from '../utils/buildLinkTree';

describe('buildLinkTree', () => {
  it('copies ordered roots and preserves optional and extra fields', () => {
    const languages = ['en'];
    const first = {
      href: 'chapter',
      title: undefined,
      rels: [],
      languages,
      depth: 0,
      hasChildren: undefined,
      parentHref: undefined,
      position: 0,
    };
    const second = { href: 'chapter', position: 1, extra: 'metadata' };
    const links = buildLinkTree([first, second]);

    expect(links).toStrictEqual([
      { href: 'chapter', title: undefined, rels: [], languages },
      { href: 'chapter', extra: 'metadata' },
    ]);
    expect(links[0]).not.toBe(first);
    expect(links[0].languages).toBe(languages);
    expect(first.position).toBe(0);
    expect(buildLinkTree([])).toStrictEqual([]);
  });

  it('orders roots with reversed or missing positions', () => {
    expect(
      buildLinkTree([
        { href: 'last', position: 2 },
        { href: 'middle', position: 1 },
        { href: 'first' },
      ])
    ).toStrictEqual([{ href: 'first' }, { href: 'middle' }, { href: 'last' }]);
  });

  it('checks parent references even when positions match array indices', () => {
    expect(
      buildLinkTree([
        { href: 'root', position: 0 },
        { href: 'orphan', position: 1, parentHref: 'missing' },
        { href: 'child', position: 2, parentHref: 'root' },
      ])
    ).toStrictEqual([
      { href: 'root', children: [{ href: 'child' }] },
      { href: 'orphan' },
    ]);
  });

  it('attaches descendants before their parents and sorts siblings', () => {
    expect(
      buildLinkTree([
        { href: 'leaf', parentHref: 'second', position: 0 },
        { href: 'second', parentHref: 'root', position: 1 },
        { href: 'root', position: 0 },
        { href: 'first', parentHref: 'root', position: 0 },
      ])
    ).toStrictEqual([
      {
        href: 'root',
        children: [
          { href: 'first' },
          { href: 'second', children: [{ href: 'leaf' }] },
        ],
      },
    ]);
  });
});
