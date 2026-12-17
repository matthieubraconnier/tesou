# Icône TesOu 0.30.2

La petite fille et son ballon rouge reprennent l’identité de `assets/mur.webp`.
La demande du 16 décembre 2026 concerne l’icône de l’application sur le téléphone.

`TesOu-Icone-0.30.2-source.png` est l’illustration produite par l’outil intégré
de génération d’images, avec `assets/mur.webp` comme référence. Le fichier
original est conservé. `TesOu-Icone-0.30.2.png` est l’aperçu exporté à 512 px.

Pour reproduire les exports Android, avec Pillow installé :

```sh
python3 scripts/export_launcher_icons.py
```

Le script ajuste uniquement la taille et le cadrage sur le fond crème de
l’illustration. Il ne retouche pas le dessin. Pour l’icône adaptative, les
éléments visibles restent dans un cercle central de 62 dp sur un calque de
108 dp, à l’intérieur de la zone sûre Android de 66 dp. Les cinq PNG classiques
servent aux versions Android antérieures à 8. Les masques sont appliqués par
le lanceur, sans découpe définitive dans l’image.

La version colorée est fournie ; aucun calque monochrome spécifique n’est ajouté.
La prise en charge du thème dépend donc du lanceur et de la version Android.

Référence : [icônes adaptatives Android](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive).

## Consigne de génération finale

> Create ONE finished square Android launcher app icon for TesOu, based on the
> provided reference image, the existing app’s brand illustration. Keep the
> same happy little girl with a ponytail, hoodie and boots, joyfully running to
> the right while firmly holding the string of a red heart-shaped balloon.
> Simplify the black stencil illustration strongly so the girl and red balloon
> read clearly at 48 px. Keep the girl fully in frame. Remove the dog, paper
> plane, ground and scenery. No words, lettering, watermark, frame, shadow or
> device mockup. Black ink and a bright warm red balloon on a uniform warm
> cream background. One square image with generous padding for Android masks.

La première proposition, composée du ballon seul, n’est pas utilisée dans
l’application : Matthieu a demandé la petite fille.
