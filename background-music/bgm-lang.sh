# Texts of the Background Music boxes, sourced by the RetroPie menu entries.
# They follow the EmulationStation language (UI settings > Language);
# BGM_LANG=fr|en at install time forces one (file "langue" next to this one).
L=$(cat /opt/retropie/configs/imp/bgm/langue 2>/dev/null)
[ -n "$L" ] || L=$(sed -n 's/.*name="Language" value="\([^"]*\)".*/\1/p' /opt/retropie/configs/all/emulationstation/es_settings.cfg 2>/dev/null | head -1)
if [ "$L" = fr ]; then
  T_ON="Musique de fond : ON"; T_OFF="Musique de fond : OFF"; T_P="Musique en pause"; T_R="Musique : reprise"
  T_V="Volume : %s %%"; T_F0="Aucun fondu"; T_F="Fondu : %s s"
else
  T_ON="Background music: ON"; T_OFF="Background music: OFF"; T_P="Music paused"; T_R="Music resumed"
  T_V="Volume: %s %%"; T_F0="No fade"; T_F="Fade: %s s"
fi
