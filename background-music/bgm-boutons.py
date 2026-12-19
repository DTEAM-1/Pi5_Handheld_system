#!/usr/bin/env python3
"""Boutons de la manette pour la musique de fond d'EmulationStation.

L2 = pièce précédente, R2 = pièce suivante, L3 = musique on/off, R3 = pause / reprise.
Agit seulement quand la musique a sa place : carrousel des consoles ou
menu RetroPie, et aucun jeu en cours.

Numéros des boutons, dans cet ordre :
  1. /opt/retropie/configs/imp/bgm/boutons.cfg  (precedente=11, suivante=13, onoff=14, pauseman=15)
  2. es_input.cfg d'EmulationStation (lefttrigger, righttrigger, leftthumb, rightthumb)
  3. config RetroArch de la manette (input_l2_btn, input_r2_btn, input_l3_btn, input_r3_btn)

  bgm-boutons.py          tourne en arrière-plan
  bgm-boutons.py --test   affiche la manette, la source des numéros et chaque bouton appuyé
"""
import glob
import os
import select
import struct
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

BGM = '/opt/retropie/configs/imp/bgm'
CTL = f'{BGM}/bgm-ctl.sh'
PERSO = f'{BGM}/boutons.cfg'
ES_CFG = '/opt/retropie/configs/all/emulationstation/es_input.cfg'
RA_DIR = '/opt/retropie/configs/all/retroarch-joypads'
ES_NOMS = {'lefttrigger': 'precedente', 'righttrigger': 'suivante', 'leftthumb': 'onoff', 'rightthumb': 'pauseman'}
RA_NOMS = {'input_l2_btn': 'precedente', 'input_r2_btn': 'suivante', 'input_l3_btn': 'onoff', 'input_r3_btn': 'pauseman'}
ACTIONS = ('precedente', 'suivante', 'onoff', 'pauseman')
EVENEMENT = struct.Struct('IhBB')        # struct js_event : temps, valeur, type, numéro
JS_BOUTON = 0x01
TEST = '--test' in sys.argv


def nom_js(js):
    try:
        with open(f'/sys/class/input/{os.path.basename(js)}/device/name') as f:
            return f.read().strip()
    except OSError:
        return ''


def carte_perso():
    carte = {}
    try:
        with open(PERSO) as f:
            for ligne in f:
                cle, _, val = ligne.partition('=')
                if cle.strip() in ACTIONS and val.strip().isdigit():
                    carte[int(val.strip())] = cle.strip()
    except OSError:
        pass
    return carte


def carte_es(nom):
    try:
        racine = ET.parse(ES_CFG).getroot()
    except (OSError, ET.ParseError):
        return {}
    for ic in racine.iter('inputConfig'):
        if ic.get('type') == 'joystick' and ic.get('deviceName') == nom:
            return {int(e.get('id')): ES_NOMS[e.get('name')] for e in ic.iter('input')
                    if e.get('name') in ES_NOMS and e.get('type') == 'button'}
    return {}


def carte_ra(nom):
    for cfg in glob.glob(f'{RA_DIR}/*.cfg'):
        valeurs = {}
        try:
            with open(cfg, errors='replace') as f:
                for ligne in f:
                    cle, _, val = ligne.partition('=')
                    valeurs[cle.strip()] = val.strip().strip('"')
        except OSError:
            continue
        if valeurs.get('input_device') != nom:
            continue
        return {int(valeurs[c]): a for c, a in RA_NOMS.items() if valeurs.get(c, '').isdigit()}
    return {}


def connue(nom):
    """Manette configurée dans EmulationStation ou RetroArch."""
    try:
        racine = ET.parse(ES_CFG).getroot()
        if any(ic.get('deviceName') == nom for ic in racine.iter('inputConfig')
               if ic.get('type') == 'joystick'):
            return True
    except (OSError, ET.ParseError):
        pass
    return bool(carte_ra(nom))


def trouver():
    """(liste des js de la manette, nom, carte, source)"""
    noms = {}
    for js in sorted(glob.glob('/dev/input/js*')):
        noms.setdefault(nom_js(js), []).append(js)
    for nom, liste in noms.items():
        if not nom or not connue(nom):
            continue
        for source, carte in (('boutons.cfg', carte_perso()), ('es_input.cfg', carte_es(nom)),
                              ('retroarch-joypads', carte_ra(nom))):
            if carte:
                return liste, nom, carte, source
    return [], None, {}, None


def musique_active():
    if os.path.exists('/dev/shm/bgm.jeu'):
        return False
    try:
        with open('/dev/shm/bgm.vue') as f:
            return f.read().strip() == 'play'
    except OSError:
        return False


def ecouter(liste, carte):
    fichiers = []
    try:
        fichiers = [open(js, 'rb', buffering=0) for js in liste]
        while True:
            prets, _, _ = select.select(fichiers, [], [])
            for f in prets:
                donnees = f.read(EVENEMENT.size)
                if len(donnees) < EVENEMENT.size:
                    return
                _, valeur, typ, num = EVENEMENT.unpack(donnees)
                if typ != JS_BOUTON or valeur != 1:
                    continue
                action = carte.get(num)
                if TEST:
                    print(f'{os.path.basename(f.name)} bouton {num} -> {action or "-"} '
                          f'(musique active : {musique_active()})', flush=True)
                if action and musique_active():
                    subprocess.Popen([CTL, action], stdin=subprocess.DEVNULL,
                                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                     start_new_session=True)
    except OSError:
        return
    finally:
        for f in fichiers:
            f.close()


def main():
    while True:
        liste, nom, carte, source = trouver()
        if not liste:
            if TEST:
                print('Aucune manette avec L2/R2/L3/R3 trouvée (es_input.cfg, retroarch-joypads, boutons.cfg)')
                return
            time.sleep(5)
            continue
        if TEST:
            print(f'Manette : {nom} ({", ".join(liste)})')
            print(f'Source : {source} -> ' + ', '.join(f'{n} = {a}' for n, a in sorted(carte.items())))
            print('Appuie sur des boutons (Ctrl+C pour quitter)', flush=True)
        ecouter(liste, carte)
        time.sleep(2)


if __name__ == '__main__':
    try:
        main()
    except KeyboardInterrupt:
        pass
