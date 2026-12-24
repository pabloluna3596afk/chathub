<script>
import countries from 'shared/constants/countries.js';
import parsePhoneNumber from 'libphonenumber-js';
import MenuPopover from 'dashboard/components-next/dropdown-menu/MenuPopover.vue';
import {
  getActiveCountryCode,
  getActiveDialCode,
} from 'shared/components/PhoneInput/helper';

export default {
  components: { MenuPopover },
  props: {
    modelValue: {
      type: [String, Number],
      default: '',
    },
    placeholder: {
      type: String,
      default: '',
    },
    readonly: {
      type: Boolean,
      default: false,
    },
    styles: {
      type: Object,
      default: () => {},
    },
    error: {
      type: Boolean,
      default: false,
    },
  },
  emits: ['blur', 'setCode', 'update:modelValue'],
  data() {
    return {
      showDropdown: false,
      activeCountryCode: getActiveCountryCode(),
      activeDialCode: getActiveDialCode(),
      phoneNumber: this.modelValue,
    };
  },
  computed: {
    countries() {
      return [
        {
          name: this.dropdownFirstItemName,
          dial_code: '',
          emoji: '',
          id: '',
        },
        ...countries,
      ];
    },
    dropdownFirstItemName() {
      return this.activeCountryCode ? 'Clear selection' : 'Select Country';
    },
    countryItems() {
      return this.countries.map(country => ({
        ...country,
        value: country.id,
        label: `${country.emoji} ${country.name} ${country.dial_code}`.trim(),
        isSelected: country.id === this.activeCountryCode,
        action: 'selectCountry',
      }));
    },
    activeCountry() {
      if (this.activeCountryCode) {
        return this.countries.find(
          country => country.id === this.activeCountryCode
        );
      }
      return '';
    },
  },
  watch: {
    modelValue() {
      const number = parsePhoneNumber(this.modelValue);
      if (number) {
        this.activeCountryCode = number.country;
        this.activeDialCode = `+${number.countryCallingCode}`;
        this.phoneNumber = this.modelValue.replace(
          `+${number.countryCallingCode}`,
          ''
        );
      }
    },
  },
  mounted() {
    this.setActiveCountry();
  },
  methods: {
    onChange(e) {
      this.phoneNumber = e.target.value;
      this.$emit('update:modelValue', e.target.value);
      this.$emit('setCode', this.activeDialCode);
    },
    onBlur(e) {
      this.$emit('blur', e.target.value);
    },
    onSelectCountry(country) {
      if (!country || !this.showDropdown) return;
      this.activeCountryCode = country.id;
      this.activeDialCode = country.dial_code;
      this.$emit('setCode', country.dial_code);
      this.showDropdown = false;
      this.$refs.phoneNumberInput.focus();
    },
    setActiveCountry() {
      const { phoneNumber } = this;
      if (!phoneNumber) return;
      const number = parsePhoneNumber(phoneNumber);
      if (number) {
        this.activeCountryCode = number.country;
        this.activeDialCode = number.countryCallingCode;
      }
    },
    toggleCountryDropdown() {
      this.showDropdown = !this.showDropdown;
    },
  },
};
</script>

<template>
  <div class="relative phone-input--wrap">
    <MenuPopover
      v-model:open="showDropdown"
      chat-menu
      show-search
      align="start"
      :menu-items="countryItems"
      :label="$t('CONTACT_FORM.FORM.COUNTRY.SELECT_COUNTRY')"
      :search-placeholder="$t('GENERAL.PHONE_INPUT.PLACEHOLDER')"
      :restore-focus-on-select="false"
      panel-class="w-64 max-w-[calc(100vw-2rem)]"
      @action="onSelectCountry"
    >
      <template #trigger>
        <div
          class="flex w-full items-center justify-start border-none outline outline-1 rounded-lg bg-n-alpha-black2"
          :class="
            error
              ? 'outline-n-ruby-8 dark:outline-n-ruby-8 hover:outline-n-ruby-9 dark:hover:outline-n-ruby-9 mb-1'
              : 'mb-4 outline-n-weak dark:outline-n-weak hover:outline-n-slate-6 dark:hover:outline-n-slate-6'
          "
        >
          <button
            type="button"
            :disabled="readonly"
            :aria-label="$t('CONTACT_FORM.FORM.COUNTRY.SELECT_COUNTRY')"
            :aria-expanded="showDropdown"
            aria-haspopup="dialog"
            class="cursor-pointer py-2 pr-1.5 pl-2 rounded-tl-lg rounded-bl-lg flex items-center justify-center gap-1.5 bg-n-solid-3 h-10 w-14"
            @click.prevent="toggleCountryDropdown"
          >
            <h5 v-if="activeCountry" class="mb-0">
              {{ activeCountry.emoji }}
            </h5>
            <fluent-icon v-else icon="globe" class="fluent-icon" size="16" />
            <fluent-icon icon="chevron-down" class="fluent-icon" size="12" />
          </button>
          <span
            v-if="activeDialCode"
            class="flex py-2 ltr:pl-2 rtl:pr-2 text-base font-normal leading-normal text-n-slate-12"
          >
            {{ activeDialCode }}
          </span>
          <input
            ref="phoneNumberInput"
            :value="phoneNumber"
            type="tel"
            class="no-margin !rounded-tl-none !rounded-bl-none !outline-none !border-0 font-normal !w-full !bg-transparent text-base !px-1.5 placeholder:font-normal"
            :placeholder="placeholder"
            :readonly="readonly"
            :style="styles"
            @input="onChange"
            @blur="onBlur"
          />
        </div>
      </template>
    </MenuPopover>
  </div>
</template>
