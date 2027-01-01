namespace :captain do
  desc 'Batería de Captain. Simulada por defecto (gratis). Real solo con CAPTAIN_EVAL_REAL=1 y la clave en CAPTAIN_EVAL_API_KEY. ' \
       'Opciones: IDS, CASES, REPEAT, REPEAT_CRITICAL, CAPTAIN_EVAL_MAX_USD (tope por corrida, 5 por defecto), CAPTAIN_EVAL_DIR'
  task eval: :environment do
    Captain::Eval::Launcher.new.perform
  rescue Captain::Eval::Launcher::Refused => e
    abort e.message
  end
end
