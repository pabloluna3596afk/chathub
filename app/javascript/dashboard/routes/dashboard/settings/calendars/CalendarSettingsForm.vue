<script setup>
import { computed, ref, watch } from 'vue';
import {
  CalendarResourcesAPI,
  CalendarSchedulesAPI,
} from 'dashboard/api/integrations/calendarBooking';
import SettingsFieldSection from 'dashboard/components-next/Settings/SettingsFieldSection.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CalendarExternalNotices from '../citas/CalendarExternalNotices.vue';

const props = defineProps({
  calendar: { type: Object, required: true },
  resources: { type: Array, required: true },
  agents: { type: Array, required: true },
  connection: { type: Object, required: true },
  busy: Boolean,
  reconnectRequired: Boolean,
});
const emit = defineEmits([
  'dirty',
  'updated',
  'reconnect',
  'disconnect',
  'toggle',
]);
const notices = ref(null);
const name = ref('');
const people = ref([]);
const baseline = ref('');
const snapshot = () =>
  JSON.stringify({ name: name.value, people: people.value });
const reset = () => {
  name.value = props.calendar.summary;
  people.value = props.resources.map(person => ({
    id: person.id,
    name: person.name,
    kind: person.kind,
    user_id: person.user_id,
    phone_number: person.phone_number || '',
    email: person.email || '',
  }));
  if (!people.value.length) {
    people.value = [
      {
        id: null,
        name: '',
        kind: 'team',
        user_id: null,
        phone_number: '',
        email: '',
      },
    ];
  }
  baseline.value = snapshot();
};
const configuredPeople = computed(() =>
  people.value.filter(
    person =>
      person.id ||
      person.name.trim() ||
      person.user_id ||
      person.phone_number ||
      person.email
  )
);
// The notices use the saved person (phone, active), not the unsaved form copy.
const openNotices = person =>
  notices.value.open(props.resources.find(item => item.id === person.id));
const dirty = computed(() => snapshot() !== baseline.value);
watch(dirty, value => emit('dirty', value));
watch(() => props.calendar.id, reset, { immediate: true });
watch(
  () => props.resources,
  () => {
    if (!dirty.value) reset();
  }
);
const save = async () => {
  if (
    !name.value.trim() ||
    configuredPeople.value.some(
      person =>
        !person.name.trim() || (person.kind === 'team' && !person.user_id)
    )
  )
    throw new Error('invalid_calendar_settings');
  const original = JSON.parse(baseline.value);
  if (name.value !== original.name) {
    await CalendarSchedulesAPI.update(props.calendar.id, {
      display_name: name.value.trim(),
    });
    original.name = name.value;
    baseline.value = JSON.stringify(original);
  }
  // Save only changed fields so other resources sharing this calendar stay intact.
  await configuredPeople.value.reduce(async (previousSave, person) => {
    await previousSave;
    if (!person.id) {
      const { id, ...attributes } = person;
      const { data } = await CalendarResourcesAPI.create({
        ...attributes,
        calendar_connection_calendar_id: props.calendar.id,
      });
      Object.assign(person, { id: data.payload.id });
      Object.assign(
        original.people.find(item => !item.id),
        person
      );
      baseline.value = JSON.stringify(original);
      return;
    }
    const previous = original.people.find(item => item.id === person.id);
    const changes = Object.fromEntries(
      Object.entries(person).filter(
        ([key, value]) => key !== 'id' && value !== previous[key]
      )
    );
    if (Object.keys(changes).length) {
      await CalendarResourcesAPI.update(person.id, changes);
      Object.assign(previous, person);
      baseline.value = JSON.stringify(original);
    }
  }, Promise.resolve());
  emit('updated');
};
defineExpose({
  save,
  discard: () => {
    const original = JSON.parse(baseline.value);
    name.value = original.name;
    people.value = original.people;
  },
});
</script>

<template>
  <div class="flex min-w-0 flex-col gap-3">
    <SettingsFieldSection align-top :label="$t('APPOINTMENTS_SETUP.NAME')">
      <Input
        v-model="name"
        :aria-label="$t('APPOINTMENTS_SETUP.NAME')"
        :disabled="busy"
      />
    </SettingsFieldSection>
    <SettingsFieldSection
      v-for="person in people"
      :key="person.id || 'new'"
      align-top
      :label="$t('CALENDAR_SETTINGS.PEOPLE')"
    >
      <div class="flex flex-col gap-3">
        <ComboBox
          v-model="person.kind"
          :options="
            ['team', 'external', 'place'].map(value => ({
              value,
              label: $t(`APPOINTMENTS_SETUP.${value.toUpperCase()}`),
            }))
          "
          :label="$t('APPOINTMENTS_SETUP.TYPE')"
          :allow-deselect="false"
          :disabled="busy"
          @update:model-value="person.user_id = null"
        />
        <ComboBox
          v-if="person.kind === 'team'"
          v-model="person.user_id"
          chat-menu
          compact-rows
          has-thumbnail
          :options="
            agents.map(agent => ({
              value: agent.id,
              label: agent.name,
              thumbnail: { name: agent.name, src: agent.thumbnail },
            }))
          "
          :placeholder="$t('APPOINTMENTS_SETUP.MEMBER')"
          :aria-label="$t('APPOINTMENTS_SETUP.MEMBER')"
          @update:model-value="
            person.name =
              agents.find(agent => agent.id === $event)?.name || person.name
          "
        />
        <p
          v-if="calendar.is_enabled && !resources.some(person => person.active)"
          role="status"
          class="m-0 text-body-main text-n-slate-11"
        >
          {{ $t('CALENDAR_SETTINGS.CHOOSE_PERSON') }}
        </p>
        <Input
          v-model="person.name"
          :label="$t('APPOINTMENTS_SETUP.NAME')"
          :disabled="busy"
        />
        <template v-if="person.kind === 'external'">
          <Input
            v-model="person.phone_number"
            :label="$t('APPOINTMENTS_SETUP.PHONE')"
            type="tel"
            :disabled="busy"
          />
          <Input
            v-model="person.email"
            :label="$t('APPOINTMENTS_SETUP.EMAIL')"
            type="email"
            :disabled="busy"
          />
          <Button
            v-if="person.id"
            type="button"
            intent="secondary"
            class="self-start"
            :label="$t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.OPEN')"
            :aria-label="
              $t('APPOINTMENTS_SETUP.EXTERNAL_NOTICES.TITLE', {
                name: person.name,
              })
            "
            :disabled="busy"
            @click="openNotices(person)"
          />
        </template>
      </div>
    </SettingsFieldSection>
    <CalendarExternalNotices ref="notices" @updated="emit('updated')" />
    <SettingsFieldSection
      align-top
      :label="$t('CALENDAR_SETTINGS.GOOGLE_ACCOUNT')"
    >
      <div class="flex flex-wrap items-center gap-2">
        <span class="min-w-0 break-all text-body-main text-n-slate-12">{{
          connection.email
        }}</span>
        <Button
          v-if="reconnectRequired"
          intent="secondary"
          :label="$t('APPOINTMENTS_SETUP.RECONNECT')"
          :disabled="busy"
          @click="emit('reconnect')"
        />
        <Button
          intent="destructive"
          variant="ghost"
          color="ruby"
          :label="$t('CALENDAR_SETTINGS.DISCONNECT_ACCOUNT')"
          :disabled="busy"
          @click="emit('disconnect')"
        />
      </div>
    </SettingsFieldSection>
    <SettingsFieldSection
      align-top
      :label="$t('CALENDAR_SETTINGS.USE_CALENDAR')"
      :help-text="$t('CALENDAR_SETTINGS.PAUSE_HELP')"
    >
      <label class="m-0 flex items-center gap-2 text-body-main text-n-slate-12">
        <Checkbox
          :model-value="!calendar.is_enabled"
          :disabled="busy"
          @update:model-value="emit('toggle')"
        />
        {{ $t('CALENDAR_SETTINGS.USE_CALENDAR') }}
      </label>
    </SettingsFieldSection>
  </div>
</template>
