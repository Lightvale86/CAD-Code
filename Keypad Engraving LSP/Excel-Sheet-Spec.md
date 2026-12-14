# Keypad Engraving: Excel Sheet Spec

## 1. File
1. Always an .xlsx workbook.
2. Data is on the first sheet. The sheet name can be anything, so the routine reads the first sheet by position.
3. No merged cells or formulas are expected.

## 2. Layout
1. Row 1 is the header row. Data starts on row 2.
2. One row is one keypad. There is no quantity column.
3. Blocks are placed in sheet row order.

| | A | B | C | D | E |
|---|---|---|---|---|---|
| 1 | BUTTONS | BUTTON_1 | BUTTON_2 | BUTTON_3 | BUTTON_4 |
| 2 | 4 | ON | SCENE 1 | SCENE 2 | OFF |
| 3 | 2 | ON | OFF | | |

## 3. Block key
1. The column headed `BUTTONS` holds the button count as a number (2, 3, 4).
2. The block name is built from it: `KEYPAD (<n> BUTTON)`, for example `KEYPAD (4 BUTTON)`.
3. If the count is blank or no block of that name exists in the drawing, the row is skipped and listed at the end of the run.

## 4. Column to attribute mapping
1. Columns are matched by header text, not position. A header that matches a tag name (`BUTTON_1`, `BUTTON_2`, ...) fills that tag.
2. Headers that are not tag names (for example room or notes) are ignored.
3. Tags the block does not have are skipped. For example, a 2-button keypad ignores `BUTTON_3` and `BUTTON_4`.
4. A blank cell gives a blank attribute value.
5. Adding a larger keypad later only needs new `BUTTON_n` columns.

## 5. Open items
1. Column A holds the number only, and bad rows are skipped and listed. These are defaults that Light can change.
