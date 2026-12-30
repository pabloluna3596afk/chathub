import { parse } from '@vue/compiler-sfc';

const VERTICAL_OVERFLOW =
  /(?:^|[\s:'"`])!?overflow(?:-y)?-(?:auto|scroll)(?=$|[\s'"`;])/;
const HIDDEN_SCROLLBAR =
  /no-scrollbar|scrollbar-width:none|webkit-scrollbar\]:!?hidden/;

export function findNativeScrollbars(source) {
  const { descriptor } = parse(source);
  const findings = [];
  const visit = node => {
    if (node.type === 1) {
      const classes = node.props
        .filter(
          prop =>
            /class$/.test(prop.name) ||
            (prop.type === 7 &&
              prop.name === 'bind' &&
              /class$/i.test(prop.arg?.content || ''))
        )
        .map(prop => prop.value?.content || prop.exp?.content || '')
        .join(' ');
      const shared = node.props.some(
        prop => prop.type === 7 && prop.name === 'overlay-scrollbar'
      );
      if (
        VERTICAL_OVERFLOW.test(classes) &&
        !HIDDEN_SCROLLBAR.test(classes) &&
        !shared
      ) {
        findings.push({ line: node.loc.start.line, tag: node.tag, classes });
      }
    }
    (node.children || []).forEach(visit);
  };
  if (descriptor.template) visit(descriptor.template.ast);
  [descriptor.script, descriptor.scriptSetup, ...descriptor.styles]
    .filter(Boolean)
    .forEach(block => {
      block.content.split('\n').forEach((line, index) => {
        if (VERTICAL_OVERFLOW.test(line)) {
          findings.push({
            line: block.loc.start.line + index,
            tag: block.type,
            classes: line.trim(),
          });
        }
      });
    });
  return findings;
}
