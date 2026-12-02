#!/bin/sh
# Trigger SBC onboarding wizard on first interactive login
if [ -t 0 ] && [ ! -f /var/lib/misc/.sbc_onboarding_done ] && [ ! -f /var/lib/radxa/.onboarding_done ] && [ ! -f /var/lib/orangepi/.onboarding_done ] && [ ! -f /var/lib/bananapi/.onboarding_done ]; then
  if [ -x /usr/local/bin/sbc-onboarding ]; then
    /usr/local/bin/sbc-onboarding
  elif [ -x /usr/local/bin/radxa-onboarding ]; then
    /usr/local/bin/radxa-onboarding
  fi
fi
