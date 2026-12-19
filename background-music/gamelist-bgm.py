#!/usr/bin/env python3
"""Writes the "Background Music" entries of the RetroPie menu game list.

  gamelist-bgm.py [--lang fr|en] gamelist.xml...

Replaces the ./imp folder entry and every ./imp/... entry. The rest of the
game list is kept. Quit EmulationStation first: it rewrites its game lists.
"""
import sys
import xml.etree.ElementTree as ET

TEXT = {
    'fr': {
        'imp': ('Background Music', 'Musique de fond du carrousel et du menu RetroPie.'),
        'onoff': ('Musique on/off', 'Active ou coupe la musique de fond (aussi : L3).'),
        'pause': ('Pause / Reprise', 'Met la musique en pause ou la reprend (aussi : R3).'),
        'prev': ('Pièce précédente', 'Revient à la pièce précédente (aussi : L2).'),
        'next': ('Pièce suivante', 'Passe à la pièce suivante (aussi : R2).'),
        'volume': ('{Volume}', 'Volume de la musique de fond.'),
        'fade': ('{Fondu}', 'Durée du fondu de transition.'),
        'f0': ('Aucun fondu', 'Coupe et reprend sans fondu.'),
        'f10': ('Fondu court (1 s)', 'Fondu de 1 seconde.'),
        'f20': ('Fondu normal (2 s)', 'Fondu de 2 secondes.'),
        'f40': ('Fondu long (4 s)', 'Fondu de 4 secondes.'),
        'vol': ('Volume {} %', 'Musique de fond à {} %.'),
    },
    'en': {
        'imp': ('Background Music', 'Music in the system carousel and the RetroPie menu.'),
        'onoff': ('Music on/off', 'Turns the background music on or off (also: L3).'),
        'pause': ('Pause / Resume', 'Pauses or resumes the music (also: R3).'),
        'prev': ('Previous track', 'Goes back to the previous track (also: L2).'),
        'next': ('Next track', 'Skips to the next track (also: R2).'),
        'volume': ('{Volume}', 'Volume of the background music.'),
        'fade': ('{Fade}', 'Length of the fade in and out.'),
        'f0': ('No fade', 'Stops and starts without a fade.'),
        'f10': ('Short fade (1 s)', '1 second fade.'),
        'f20': ('Normal fade (2 s)', '2 second fade.'),
        'f40': ('Long fade (4 s)', '4 second fade.'),
        'vol': ('Volume {} %', 'Background music at {} %.'),
    },
}


def entries(lang):
    t = TEXT[lang]
    e = [
        ('folder', './imp', 'imp', '', 'imp.png'),
        ('game', './imp/Musique on-off.sh', 'onoff', 'a', 'impsettingmusicon.png'),
        ('game', './imp/Pause - Reprise.sh', 'pause', 'b', 'imppause.png'),
        ('game', './imp/Piece precedente.sh', 'prev', 'c', 'impprevious.png'),
        ('game', './imp/Piece suivante.sh', 'next', 'd', 'impnext.png'),
        ('folder', './imp/Volume', 'volume', 'e', 'impvolume.png'),
        ('folder', './imp/Fondu', 'fade', 'f', 'impsettingfadeon.png'),
        ('game', './imp/Fondu/Fondu 0.sh', 'f0', 'f0', 'impsettingfadeoff.png'),
        ('game', './imp/Fondu/Fondu 10.sh', 'f10', 'f1', 'impsettingfadeon5.png'),
        ('game', './imp/Fondu/Fondu 20.sh', 'f20', 'f2', 'impsettingfadeon.png'),
        ('game', './imp/Fondu/Fondu 40.sh', 'f40', 'f3', 'impsettingfadeon10.png'),
    ]
    out = [(tag, path, t[key][0], sort, t[key][1], img) for tag, path, key, sort, img in e]
    for v in range(10, 101, 10):
        out.append(('game', f'./imp/Volume/Volume {v}.sh', t['vol'][0].format(v), f'v{v:03d}',
                    t['vol'][1].format(v), f'impvolume{v}.png'))
    return out


def write(path, lang):
    tree = ET.parse(path)
    root = tree.getroot()
    for e in list(root):
        p = e.findtext('path') or ''
        if p == './imp' or p.startswith('./imp/'):
            root.remove(e)
    for tag, p, name, sort, desc, img in entries(lang):
        e = ET.SubElement(root, tag)
        for k, v in (('path', p), ('name', name), ('sortname', sort), ('desc', desc), ('image', './icons/' + img)):
            if v:
                ET.SubElement(e, k).text = v
    ET.indent(tree, '\t')
    tree.write(path, encoding='utf-8', xml_declaration=True)
    print(f'   {path}: Background Music entries written ({lang})')


args = sys.argv[1:]
lang = 'fr'
if args[:1] == ['--lang']:
    lang, args = args[1], args[2:]
if lang not in TEXT or not args:
    sys.exit(__doc__)
for a in args:
    write(a, lang)
