# A customer message made only of thanks, greetings or «anything else?» offers (es/en) carries no request. The loop guard
# uses it to tell a courtesy robot from a person who keeps asking new things.
module Captain::Conversation::Courtesy
  WORDS = %w[gracias muchas muy amable por su tu respuesta a usted de nada con gusto en que mas puedo puede ayudarle ayudarte ayudar
             algo desea necesita no ok okay vale listo perfecto bien bueno entendido excelente genial claro hola buenas buenos dias
             tardes noches adios chao hasta luego estoy para servirle servirte igualmente saludos cordial thanks thank you great good
             fine cool bye hello hi sure welcome again so very lot much anything else can i help with how may].to_set.freeze

  module_function

  # True when what the customer wrote in these messages is the same text again or only courtesy.
  def nothing_new?(messages)
    texts = messages.select(&:incoming?).map { |message| normalize(message.content) }
    texts.any? && texts.all? { |text| texts.count(text) > 1 || only?(text) }
  end

  def normalize(text) = I18n.transliterate(text.to_s.downcase).gsub(/[^a-z0-9?\s]/, ' ').squish

  # Expects a normalized text: no question, no number, only courtesy words.
  def only?(text)
    words = text.split
    words.any? && text.exclude?('?') && words.none? { |word| word.match?(/\d/) } && words.all? { |word| WORDS.include?(word) }
  end
end
