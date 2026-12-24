import { groupSidebarChildren } from '../sidebarSections';

const t = key => key.split('.').pop();

describe('groupSidebarChildren', () => {
  it('groups listed items in order and keeps the rest above', () => {
    const children = [
      { name: 'Report Overview' },
      { name: 'Reports Label' },
      { name: 'Reports Agent' },
      { name: 'Reports SLA' },
      { name: 'Brand new report' },
    ];
    const result = groupSidebarChildren('Reports', children, t);

    expect(result.map(item => item.label || item.name)).toEqual([
      'Report Overview',
      'Brand new report',
      'PERFORMANCE',
      'QUALITY',
    ]);
    expect(result[2].children.map(item => item.name)).toEqual([
      'Reports Agent',
      'Reports Label',
    ]);
    expect(result.flatMap(item => item.children || item)).toHaveLength(
      children.length
    );
  });

  it('leaves out headings without items', () => {
    const result = groupSidebarChildren(
      'Settings',
      [{ name: 'Settings Agents' }],
      t
    );
    expect(result.map(item => item.label)).toEqual(['PEOPLE']);
  });

  it('does not touch other groups', () => {
    const children = [{ name: 'Articles' }];
    expect(groupSidebarChildren('Portals', children, t)).toBe(children);
    expect(groupSidebarChildren('Inbox', undefined, t)).toBeUndefined();
  });
});
