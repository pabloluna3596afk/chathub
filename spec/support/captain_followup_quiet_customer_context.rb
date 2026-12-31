# The quiet customer of RG3/RG8/RG10: closed by the follow-up on WhatsApp, with an approved paid template ready.
RSpec.shared_context 'with a quiet WhatsApp customer closed by the follow-up' do
  let(:templates) do
    [{ 'name' => 'volver_a_hablar', 'language' => 'es', 'status' => 'approved', 'category' => 'UTILITY', 'namespace' => 'ns',
       'components' => [{ 'type' => 'BODY', 'text' => 'Hola {{1}}, soy {{2}}. ¿Seguimos?' }] }]
  end
  let(:template) do
    { 'name' => 'volver_a_hablar', 'language' => 'es',
      'processed_params' => { 'body' => { '1' => '{{ contact.name }}', '2' => '{{ assistant.name }}' } } }
  end
  let(:permission) { true }
  let(:followup) do
    { 'inactivity_after_minutes' => 10, 'max_nudges' => 1, 'reengagement_enabled' => true, 'reengagement_template' => template }
  end

  def template_sends = meta_sends.select { |send| send[:type] == 'template' }

  def tick(after)
    travel(after)
    Captain::Followup::Dispatcher.new(now: Time.current).perform
    run_queued_jobs
  end

  # Moves the clock to the next midday of the account that is more than 25 hours after the customer's last message.
  def next_midday
    zone = Integrations::GoogleCalendar::Timezone.for(gx_account)
    target = 25.hours.from_now.in_time_zone(zone).change(hour: 12)
    travel_to(target < 25.hours.from_now ? target.advance(days: 1) : target)
  end

  before do
    captain_whatsapp_setup(
      assistant_config: { 'followup' => followup, 'auto_resolve_after' => 30, 'allow_paid_templates' => permission },
      channel_attributes: { message_templates: templates }
    )
    gx_assistant.update!(config: gx_assistant.config.merge(
      'messaging' => { 'inboxes' => [{ 'inbox_id' => gx_inbox.id, 'enabled' => true, 'templates' => [template] }] }
    ))
    use_fake_model { |_history, call| "Respuesta #{call}" }
    customer_writes('Hola, quiero saber el precio')
    run_queued_jobs
    tick(11.minutes)
    tick(31.minutes)
  end
end
