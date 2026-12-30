# Design

The app follows the website's
[design system](https://github.com/aperez-999/nutriflow/blob/main/DESIGN.md): a paper training log
crossed with a nutrition label. Black ink on a light page, bold condensed numbers, and color kept
for the user's own data. This page covers what's specific to the iPhone.

Everything here lives in `NutriFlowApp/Design`. Screens use these tokens instead of their own values.

## Color

Colors are in the asset catalog, each with a light and a dark value.

| Role | Light | Dark | Use |
| --- | --- | --- | --- |
| `Canvas` | `#F5F5F5` | `#0A0A0A` | Page background |
| `Surface` | `#FFFFFF` | `#141414` | Panels and inputs |
| `Ink` | `#0A0A0A` | `#EDEDED` | Text and the primary button |
| `InkMuted` | `#525252` | `#A3A3A3` | Secondary text |
| `Fuel` | `#14936F` | `#17977A` | Meals, calories and nutrients |
| `Train` | `#E0561F` | `#D9561F` | Workouts |
| `Recover` | `#3C5FD9` | `#5070E8` | Check-ins, sleep and water |
| `Danger` | `#C53030` | `#FC8181` | Deleting, and going over a target |

Each flow color comes in three: `solid` for bars and marks, `text` for words and numbers, and
`subtle` for quiet fills. Outside a chart or a flow's own controls, use ink.

**Themes** (Dawn, Ocean, Forest, Dusk, and a few seasonal ones) change the page, the panels and the
accent. They're flat colors, and the three flow colors stay the same in all of them.

## Type

- **Big Shoulders** for headings and big numbers.
- **Schibsted Grotesk** for everything else.

Set type with `nfFont`, which follows both the phone's text size and the app's own setting.
Fixed-width digits are for Big Shoulders and whole numbers. In Schibsted Grotesk they widen commas
and periods too.

## Space and shape

| Token | Points | Use |
| --- | --- | --- |
| `Space.page` | 24 | From the screen's edges |
| `Space.section` | 40 | Between sections |
| `Space.group` | 20 | Between things in a section |
| `Space.inset` | 20 | Inside a panel |
| `Radius.control` | 12 | Buttons and fields |
| `Radius.panel` | 18 | Panels |

## Motion

One ease-out curve at 0.15, 0.25 and 0.6 seconds, plus springs for presses and for rows that open.
Movement shows something arriving or changing: numbers count up, bars fill, sets tick off. With
Reduce Motion on, numbers and bars go straight to their final values.

## Text sizes

At ordinary sizes the layout stays put. At the accessibility sizes, `AdaptiveRow` turns a row into
a column and `compactLineLimit` lets text take the lines it needs. Grids that can't grow, such as
the seven days of a week, stop at a size that still fits.

## Rules

- One primary button on a screen.
- Say it in a few plain words. If a line only describes the screen, leave it out.
- Every control does something real.
- Tap targets are at least 44 points where there's room.
- No gradients, glows or decorative icons.
