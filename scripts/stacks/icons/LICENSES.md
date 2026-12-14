# Icon licenses

The drawings in `outlines.json` come from these families, through the Iconify
icon sets (https://github.com/iconify/icon-sets). Each was changed in two ways:
lines were turned into filled outlines so they fit in a font, and lines heavier
than 1.5 (on a 24 box) were thinned to 1.5.

| Family | Author | Source | License |
| --- | --- | --- | --- |
| Huge Icons | Hugeicons | https://github.com/hugeicons/hugeicons | MIT |
| IconOven | Appic Marketing | https://iconoven.com/icons | MIT |
| Solar | 480 Design | https://www.figma.com/community/file/1166831539721848736 | CC BY 4.0 |
| Google Material Icons | Material Design Authors | https://github.com/material-icons/material-icons | Apache 2.0 |
| Material Symbols, Material Symbols Light | Google | https://github.com/google/material-design-icons | Apache 2.0 |
| Lucide | Lucide Contributors | https://github.com/lucide-icons/lucide | ISC |
| coolicons | Kryston Schwarze | https://github.com/krystonschwarze/coolicons | MIT |
| Material Design Icons | Pictogrammers | https://github.com/Templarian/MaterialDesign | Apache 2.0 |
| Tabler Icons | Paweł Kuna | https://github.com/tabler/tabler-icons | MIT |
| Framework7 Icons | Vladimir Kharlampidi | https://github.com/framework7io/framework7-icons | MIT |
| Boxicons, BoxIcons v2 Solid | Boxicons | https://github.com/box-icons/boxicons | MIT |
| Kineticons | Waseem Anjum | https://github.com/fabwaseem/kineticons | MIT |
| Keyline Icons | Keyline Icons | https://github.com/keyline-icons/keyline-icons | MIT |
| Kubai Line | Kubai087 | https://github.com/kubai087/kubai-icons | MIT |
| Iconaut | Iconaut | https://github.com/iconaut-design/icons | MIT |
| Mono Icons | Mono | https://github.com/mono-company/mono-icons | MIT |
| IonIcons | Ben Sperry | https://github.com/ionic-team/ionicons | MIT |
| WordPress Icons | The WordPress Contributors | https://github.com/WordPress/gutenberg/tree/HEAD/packages/icons | GPL 2.0 or later |
| ProIcons | ProCode | https://github.com/ProCode-Software/proicons | MIT |
| UIX Icons Regular, UIX Icons Solid | MD Rakib Shekh | https://github.com/mdrakibshekh/uix-icons | MIT |
| Humbleicons | Jiří Zralý | https://github.com/zraly/humbleicons | MIT |
| Prime Icons | PrimeTek | https://github.com/primefaces/primeicons | MIT |
| Font Awesome Free Solid | Dave Gandy | https://github.com/FortAwesome/Font-Awesome | CC BY 4.0 |
| Mage Icons | MageIcons | https://github.com/Mage-Icons/mage-icons | Apache 2.0 |
| Iconoir | Luca Burgio | https://github.com/iconoir-icons/iconoir | MIT |
| Phosphor | Phosphor Icons | https://github.com/phosphor-icons/core | MIT |
| Cuida Icons | Sysvale | https://github.com/Sysvale/cuida-icons | Apache 2.0 |
| Carbon | IBM | https://github.com/carbon-design-system/carbon | Apache 2.0 |
| css.gg | Astrit | https://github.com/astrit/css.gg | MIT (up to version 2.1.1) |
| andrsrxn/icons | Andrés Raxón | https://github.com/andrsrxn/icons | MIT |
| IconPark Outline | ByteDance | https://github.com/bytedance/IconPark | Apache 2.0 |
| Reicon | REICON | https://github.com/dqev/reicon | MIT |
| with icons | Evergrow | https://github.com/withevergrow/withicons | MIT |
| Myna UI Icons | Praveen Juge | https://github.com/praveenjuge/mynaui-icons | MIT |
| Athenaeum's own drawings | this project, from Solar | https://github.com/dustjacketghost/athenaeum (client/fork-icons/drawn.json) | GPL 3.0 |

Solar and Font Awesome Free are licensed under Creative Commons Attribution 4.0
International (https://creativecommons.org/licenses/by/4.0/). The app credits
both in Settings, in the "Built on Absorb" card.

`NOTICES.txt` holds each family's own copyright line and license text, taken
from the family's own project (for css.gg, from version 2.1.1, the last one
published under the MIT license, which has the same drawing). `pubspec.yaml`
lists that file under `licenses:`, so the build packs it into the app, and
Settings > Licenses shows it with the licenses of the app's other parts. The
WordPress icon is used under the GNU GPL version 3, which this app is also
licensed under (see LICENSE).

When a new family is chosen, add its entry to `NOTICES.txt`. Entries are named
`Icons: <family> (<Iconify prefix>)`, start with their names, then a blank
line, then the text, and are separated by a line of 80 hyphens (the layout
Flutter reads). `test/stacks/icon_notices_test.dart` fails until every family
in `choices.json` has one.
