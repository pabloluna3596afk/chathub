// One drawing per action, with Lucide as the reference set.
// Code (ours or upstream's) keeps asking for the icon it already names; the
// stylesheet draws the ChatHub one. New duplicates are added here, never by
// editing the components that use them.
export const ICON_ALIASES = {
  // delete, edit, duplicate
  'lucide:trash-2': 'trash',
  'woot:bin': 'trash',
  'lucide:pen': 'pencil',
  'lucide:square-pen': 'pencil',
  'woot:edit-pen': 'pencil',
  'woot:clone': 'copy',
  // states
  'lucide:circle-check-big': 'circle-check',
  'lucide:refresh-ccw': 'refresh-cw',
  'lucide:clock-3': 'clock',
  'lucide:lock': 'lock-keyhole',
  'lucide:filter': 'list-filter',
  'lucide:user': 'user-round',
  // settings
  'lucide:bolt': 'settings',
  'lucide:settings-2': 'settings',
  'woot:settings': 'settings',
  // other sets
  'ph:x-bold': 'x',
  'ph:arrow-up': 'arrow-up',
  'ph:caret-left': 'chevron-left',
  'ph:caret-right': 'chevron-right',
  'ph:caret-right-bold': 'chevron-right',
  'ph:download-simple': 'download',
  'ph:link-simple': 'link',
  'ph:paperclip': 'paperclip',
  'ph:signature': 'signature',
  'ph:smiley-sticker': 'smile',
  'ph:sparkle-fill': 'sparkles',
  'ph:quotes': 'quote',
  'ph:microphone': 'mic',
  'ph:microphone-bold': 'mic',
  'ph:microphone-slash-bold': 'mic-off',
  'ph:pause': 'pause',
  'ph:play': 'play',
  'ph:stop': 'square',
  'ph:video-camera': 'video',
  'ph:address-book': 'contact',
  'ph:identification-card': 'id-card',
  'ph:user-circle-plus': 'user-round-plus',
  'ph:building-light': 'building-2',
  'ph:files-light': 'files',
  'ph:file-pdf': 'file-text',
  'ph:article-ny-times': 'newspaper',
  'ph:calendar-dot': 'calendar',
  'ph:calendar-minus-bold': 'calendar-minus',
  'ph:chat-circle-dots': 'message-circle-more',
  'ph:chat-circle-text-bold': 'message-circle-more',
  'ph:phone-bold': 'phone',
  'ph:phone-call': 'phone-call',
  'ph:phone-call-bold': 'phone-call',
  'ph:phone-incoming': 'phone-incoming',
  'ph:phone-incoming-bold': 'phone-incoming',
  'ph:phone-outgoing': 'phone-outgoing',
  'ph:phone-outgoing-bold': 'phone-outgoing',
  'ph:phone-x': 'phone-missed',
  'ph:phone-x-bold': 'phone-missed',
  'teenyicons:text-document-solid': 'file-text',
  'teenyicons:user-circle-solid': 'circle-user-round',
};

export const withIconAliases = collections => {
  const { lucide } = collections;
  const result = { ...collections };

  Object.entries(ICON_ALIASES).forEach(([source, target]) => {
    const [set, name] = source.split(':');
    const drawing = lucide.icons[target];
    if (!drawing) throw new Error(`Unknown icon alias target: ${target}`);
    if (!result[set]) return;

    result[set] = {
      ...result[set],
      icons: {
        ...result[set].icons,
        [name]: {
          width: lucide.width ?? 24,
          height: lucide.height ?? 24,
          ...drawing,
        },
      },
    };
  });

  return result;
};
