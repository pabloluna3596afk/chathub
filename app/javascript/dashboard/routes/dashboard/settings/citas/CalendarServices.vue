<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { CalendarServicesAPI } from 'dashboard/api/integrations/calendarBooking';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import ComboBox from 'dashboard/components-next/combobox/ComboBox.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import PersonSelect from '../../calendars/PersonSelect.vue';

const props = defineProps({
  services: { type: Array, required: true },
  resources: { type: Array, required: true },
});
const emit = defineEmits(['updated']);
const { t } = useI18n();
const dialog = ref(null);
const busy = ref(false);
const error = ref('');
const form = reactive({});
const peopleIds = ref([]);
const placeIds = ref([]);
const people = computed(() =>
  props.resources.filter(item => item.kind !== 'place')
);
const places = computed(() =>
  props.resources.filter(item => item.kind === 'place')
);
const valid = computed(
  () =>
    form.name?.trim() &&
    Number(form.duration_minutes) >= 5 &&
    Number(form.duration_minutes) <= 240 &&
    Number(form.buffer_minutes) >= 0 &&
    Number(form.buffer_minutes) <= 240
);
const open = record => {
  Object.keys(form).forEach(key => delete form[key]);
  Object.assign(
    form,
    record || {
      name: '',
      duration_minutes: 30,
      buffer_minutes: 0,
      selection_mode: 'customer_choice',
      active: true,
    }
  );
  peopleIds.value = record
    ? record.calendar_resource_ids.filter(id =>
        people.value.some(item => item.id === id)
      )
    : people.value.filter(item => item.active).map(item => item.id);
  placeIds.value = record
    ? record.calendar_resource_ids.filter(id =>
        places.value.some(item => item.id === id)
      )
    : [];
  error.value = '';
  dialog.value.open();
};
const save = async () => {
  if (!valid.value || busy.value) return;
  busy.value = true;
  error.value = '';
  const attributes = {
    name: form.name.trim(),
    duration_minutes: Number(form.duration_minutes),
    buffer_minutes: Number(form.buffer_minutes),
    selection_mode: form.selection_mode,
    active: form.active,
    calendar_resource_ids: [...peopleIds.value, ...placeIds.value],
  };
  try {
    if (form.id) await CalendarServicesAPI.update(form.id, attributes);
    else await CalendarServicesAPI.create(attributes);
    dialog.value.close();
    emit('updated');
  } catch {
    error.value = t('APPOINTMENTS_SETUP.SAVE_ERROR');
  } finally {
    busy.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <Button
      type="button"
      intent="secondary"
      class="self-start"
      icon="i-lucide-plus"
      :label="$t('APPOINTMENTS_SETUP.ADD')"
      @click="open(null)"
    />
    <p v-if="!services.length" class="m-0 text-body-main text-n-slate-11">
      {{ $t('APPOINTMENTS_SETUP.EMPTY_SERVICES') }}
    </p>
    <button
      v-for="service in services"
      :key="service.id"
      type="button"
      class="flex min-w-0 items-center justify-between gap-3 rounded-md px-2.5 py-1.5 text-start hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      @click="open(service)"
    >
      <div
        class="flex min-w-0 flex-1 flex-col gap-x-3 text-body-main sm:flex-row sm:items-center sm:justify-between"
      >
        <p class="m-0 break-words text-n-slate-12">{{ service.name }}</p>
        <p v-if="!service.active" class="m-0 text-n-slate-11">
          {{ $t('APPOINTMENTS_SETUP.INACTIVE') }}
        </p>
        <p class="m-0 text-n-slate-11 sm:text-end">
          {{
            $t('APPOINTMENTS_SETUP.DURATION_VALUE', {
              count: service.duration_minutes,
            })
          }}
          ·
          {{
            people.length &&
            people.every(item =>
              service.calendar_resource_ids.includes(item.id)
            )
              ? $t('APPOINTMENTS_SETUP.WHOLE_TEAM')
              : resources
                  .filter(item =>
                    service.calendar_resource_ids.includes(item.id)
                  )
                  .map(item => item.name)
                  .join(', ')
          }}
        </p>
      </div>
      <span
        class="i-lucide-chevron-right size-3.5 shrink-0 text-n-slate-11"
        aria-hidden="true"
      />
    </button>
    <Dialog
      ref="dialog"
      compact
      body-scroll
      width="md"
      :title="$t('APPOINTMENTS_SETUP.SERVICE')"
      :confirm-button-label="$t('APPOINTMENTS_SETUP.SAVE')"
      :disable-confirm-button="!valid"
      :is-loading="busy"
      @confirm="save"
    >
      <div class="flex flex-col gap-3">
        <p v-if="error" role="alert" class="m-0 text-body-main text-n-ruby-11">
          {{ error }}
        </p>
        <Input v-model="form.name" :label="$t('APPOINTMENTS_SETUP.NAME')" />
        <div class="grid grid-cols-2 gap-3">
          <Input
            v-model="form.duration_minutes"
            type="number"
            :label="$t('APPOINTMENTS_SETUP.DURATION')"
          /><Input
            v-model="form.buffer_minutes"
            type="number"
            :label="$t('APPOINTMENTS_SETUP.BUFFER')"
          />
        </div>
        <label
          v-if="people.length"
          class="flex flex-col gap-1.5 text-body-main text-n-slate-11"
          ><span>{{ $t('APPOINTMENTS_SETUP.PEOPLE') }}</span
          ><PersonSelect
            v-model="peopleIds"
            :options="
              people.map(person => ({
                value: person.id,
                label: person.name,
                thumbnail: { name: person.name, src: person.thumbnail },
              }))
            "
            :label="$t('APPOINTMENTS_SETUP.PEOPLE')"
            multiple
        /></label>
        <ComboBox
          v-if="places.length"
          v-model="placeIds"
          :options="
            places.map(place => ({ value: place.id, label: place.name }))
          "
          :label="$t('APPOINTMENTS_SETUP.PLACE')"
          multiple
        />
        <label
          v-if="peopleIds.length > 1"
          class="flex flex-col gap-1.5 text-body-main text-n-slate-11"
          ><span>{{ $t('APPOINTMENTS_SETUP.SELECTION') }}</span
          ><TabBar
            :tabs="[
              {
                value: 'customer_choice',
                label: $t('APPOINTMENTS_SETUP.CUSTOMER_CHOICE'),
              },
              {
                value: 'first_available',
                label: $t('APPOINTMENTS_SETUP.FIRST_AVAILABLE'),
              },
            ]"
            :initial-active-tab="
              form.selection_mode === 'first_available' ? 1 : 0
            "
            @tab-changed="form.selection_mode = $event.value"
        /></label>
        <label
          v-if="form.id"
          class="flex items-center gap-2 text-body-main text-n-slate-12"
          ><Checkbox v-model="form.active" />{{
            $t('APPOINTMENTS_SETUP.ACTIVE')
          }}</label
        >
        <p
          v-if="form.future_appointments_count"
          class="m-0 text-xs text-n-slate-11"
        >
          {{
            $t('APPOINTMENTS_SETUP.FUTURE', {
              count: form.future_appointments_count,
            })
          }}
        </p>
      </div>
    </Dialog>
  </div>
</template>
