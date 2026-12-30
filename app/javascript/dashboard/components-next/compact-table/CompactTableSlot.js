import { defineComponent, renderSlot } from 'vue';

export default defineComponent({
  name: 'CompactTableSlot',
  props: {
    cellSlots: { type: Object, required: true },
    name: { type: String, required: true },
    row: { type: Object, default: null },
    group: { type: [String, Number], default: null },
    count: { type: Number, default: 0 },
    column: { type: Object, default: null },
    size: { type: Number, default: undefined },
  },
  setup(props, { slots }) {
    return () =>
      renderSlot(
        props.cellSlots,
        props.name,
        {
          row: props.row,
          group: props.group,
          count: props.count,
          column: props.column,
          size: props.size,
        },
        slots.default
      );
  },
});
