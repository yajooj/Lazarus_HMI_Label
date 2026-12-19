# Lazarus_HMI_Label

I embedded a numeric keypad inside a label — a few clicks and boom, it turns into a component.

`THmiLabel` is a normal `TLabel` that opens an on-screen numeric keypad when the user clicks it. The number confirmed with **OK** is stored in `Value`. It is built only from standard LCL controls, so there are no extra dependencies.

## Install

1. In Lazarus choose **Package > Open Package File (.lpk)** and open `SRC/LazHmiLabel.lpk`.
2. Click **Compile**, then **Use > Install**. Lazarus rebuilds the IDE and restarts.
3. The component appears on the **LAZ_HMI** palette tab.

(You can also just add `SRC/hmilabel.pas` to a project and create the label in code, as `SRC/unit1.pas` does.)

## Usage

Drop a `THmiLabel` on a form, or create it in code:

```pascal
HmiLabel1.InputMode := kmDecimal;
HmiLabel1.MinValue  := -50;
HmiLabel1.MaxValue  := 150;
HmiLabel1.OnAccept  := @HmiLabel1Accept;

procedure TForm1.HmiLabel1Accept(Sender: TObject);
begin
  NewSetpoint := HmiLabel1.Value;   // the confirmed number
end;
```

### Properties

| Property | Description |
|---|---|
| `InputMode` | `kmInteger` (negative allowed), `kmDecimal` (negative and decimal point allowed), `kmPositiveOnly` (positive integers only) |
| `MinValue` / `MaxValue` | Allowed range, checked when OK is pressed. In `kmPositiveOnly` mode a negative `MinValue` becomes 0 |
| `Value` | Current value. Setting it updates the label's `Caption`; the range is not checked when set from code |

### Events

| Event | Fired when |
|---|---|
| `OnAccept` | a valid value was confirmed with OK and stored in `Value` |
| `OnCancel` | the user pressed Exit, or another label's keypad took over |

If the typed number is invalid or outside the range, the display turns red, `Value` is not changed, and the keypad stays open.

## Demo

`SRC/project1.lpi` is a small demo project with three labels (integer, positive-only and decimal modes).

## License

[MIT](LICENSE)
