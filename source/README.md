# How it was made

Every frame is drawn by this code: Python, cairo, HarfBuzz and a small C file for the dots. The music is played from the scores here.

```
gcc -O3 -march=native -ffast-math -shared -fPIC -o dots.so dots.c -lm
AD_LANG=ar python3 camp_score.py            # music, once
AD_LANG=ar python3 camp_render.py cable     # one video; leave the name out for all
AD_LANG=ar python3 camp_stills.py out       # posters and albums
python3 camp_build.py                       # captions, calendar, folders
```

The paths at the top of the files point at the machine it was made on; change them first.

- Fonts, not included: [Alexandria](https://github.com/google/fonts/tree/main/ofl/alexandria) and [Inter](https://github.com/google/fonts/tree/main/ofl/inter), SIL Open Font License 1.1. Put them in `fonts/`.
- Recorded instruments: Versilian Community Sample Library, CC0.
- App screens: `store/screenshots` on `main`; the one for “All my photos” is from `release/1.3`.
