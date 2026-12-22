# Shared drag and drop

`useDragDrop` in `dashboard/composables/useDragDrop` owns the pinned DOM library.
Screens use this adapter rather than importing the dependency.

Pass `getItems()`, returning `{ id, element, group, index, data, disabled? }`, and
`onDrop(result)`. IDs must be unique within the controller. List and grid layouts
use the same contract; multiple columns have distinct group IDs. `getZones()` can
return `{ id, element, data: { group }, container? }` for empty columns. `element`
is the hit area; `container` is the receiving list when those are different.
An optional `activator`
is the piece's full-area native button, never a visible grip.

`onDrop` receives `id`, `data`, `fromGroup`, `toGroup`, `fromIndex`, `toIndex`, and
the ordered `{ id, group, index }` entries in `groups`. Update the Vue model there.
The adapter restores the framework-owned DOM after the drop animation, before
calling the consumer. Cancellation does not commit. Optional `onDragStart`,
`onDragOver`, `onDragEnd`, `disabled()` and `accessibility` configure screen behavior.

The pointer threshold is 5 px; touch uses 220 ms with 6 px tolerance. Nested buttons,
links, fields and `[data-no-drag]` preserve their behavior. A full-area button marked
`data-drag-trigger` permits pointer dragging and keeps Enter as its normal action.
Space picks up; arrows move; Space/Enter drops; Escape cancels. Scrolling and selection
prevention come from the library. Motion is 260 ms and follows reduced motion.
`reorderWithinGroup: false` allows transfers between columns while preserving each
column's own ordering contract.

The Vue composable refreshes registrations after rendering and destroys them before
unmount. Non-Vue hosts can use `createDragDropController`, `refresh()` and `destroy()`.

## Dependency cost

Pinned `@dnd-kit/dom@0.5.4` (MIT). An esbuild ESM bundle of both adapter exports,
with Vue external because the dashboard already ships it, measured 113,300 bytes
minified, 37,552 bytes gzip (36.67 KiB), and 31,856 bytes Brotli. This is an isolated
adapter/dependency measurement, not a claim about a complete dashboard build.
