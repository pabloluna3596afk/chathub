# Silent label learning: every number that decides what is learned, predicted or counted lives here.
#
# Measured with real labelled chats: nearest neighbours, K = 15, 256 dimensions, up to 12 customer messages and 1,500 characters per chat.
module LabelLearning::Rules
  # Vector size. text-embedding-3 vectors can be cut and renormalised without a second provider call; 256 dimensions were
  # the ones measured, and they take a sixth of the space of the 1,536 that Captain stores.
  DIMENSIONS = 256
  NEIGHBOURS = 15
  # Without this many earlier examples a guess would be noise: the account is still "studying", nothing is counted.
  MIN_EXAMPLES_TO_PREDICT = 10
  # A proposal is only made (and counted) when this share of the neighbours' weight agrees. 0.6 is the first cut of the
  # measurement table.
  MIN_CONFIDENCE = 0.6

  MAX_MESSAGES = 12
  MAX_MESSAGE_CHARS = 400
  MAX_TEXT_CHARS = 1_500
  MIN_TEXT_CHARS = 12

  # Only the most recent attempts of a label count, so old mistakes are forgotten (and old successes too).
  WINDOW = 50
  # A label is "ready" with at least 80 % of hits in its window...
  READY_ACCURACY = 0.8
  # ...and at least this many attempts in it. With 20 attempts one mistake moves the figure 5 points, so 80 % cannot be
  # reached or lost by a single chat; fewer attempts would let luck decide.
  MIN_ATTEMPTS = 20
  # Below this many examples of a label the account has "too few examples" of it, whatever its hit rate.
  MIN_EXAMPLES_PER_LABEL = 5
  MIN_LABELS = 2

  # Internal spending brake: chats whose vector is calculated per account and day. A bulk labelling of a whole inbox
  # cannot turn into a bill; what is left over is simply not learned (no backfill, no queue).
  DAILY_CHAT_CAP = 200
  # After a provider failure the account is left alone for a while instead of failing once per label change.
  FAILURE_COOLDOWN = 15.minutes
  # Two jobs for the same chat must not pay for the same vector twice.
  LOCK_TTL = 2.minutes

  # --- Proposals shown in the chats (the "Experimental" switch) ---
  # The goal shown on the screen: 8 hits out of 10.
  GOAL_TENTHS = 8
  # One chat in this many never gets a proposal shown, so that part of the hit rate keeps being measured blind: a person
  # who sees a proposal is influenced by it, and counting those would only measure how much the team trusts ChatHub.
  HOLDOUT_EVERY = 5
  # Proposals calculated per account and day (the other half of the spending brake; learning has its own cap).
  SUGGESTION_DAILY_CAP = 300
  # A chat with no proposal is looked at again once, when the customer has written this many messages.
  SECOND_LOOK_AT = 4
  # Labels shown in the screen before "see all".
  PANEL_LABELS_SHOWN = 5
  # Readiness of the labels is read once a minute for the lists, not once per card.
  READY_CACHE_TTL = 1.minute
end
