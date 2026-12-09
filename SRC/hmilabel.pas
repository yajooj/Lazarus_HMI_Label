unit HmiLabel;
// ============================================================
// THmiLabel: a label that shows a numeric keypad when clicked.
//
// INPUTS (published properties, set in Object Inspector or in code):
//   InputMode : selects which keys the keypad accepts (see below)
//   MinValue  : lowest value the user is allowed to enter
//   MaxValue  : highest value the user is allowed to enter
//   Value     : initial / current value shown in the label's Caption
//
// OUTPUT:
//   Value     : the number confirmed by the user with the OK key.
//               Read it inside the OnAccept event (or any time later).
//
// EVENTS:
//   OnAccept  : fired after a valid value was stored in Value
//   OnCancel  : fired when the user presses Cancel (or when another
//               label's keypad takes over)
//
// Input modes (TKeypadMode):
//   kmInteger      : integer numbers (negative values allowed)
//   kmDecimal      : decimal numbers (negative values allowed)
//   kmPositiveOnly : positive integers only (no minus sign, no decimal point)
//
// Range validation (when OK is pressed):
//   - The typed number must satisfy  MinValue <= number <= MaxValue.
//   - If it does not, the display turns red, Value is NOT changed and
//     the keypad stays open so the user can correct the number.
//   - The current Min and Max limits are shown on the keypad as
//     "Min: ..." and "Max: ...".
//   - In kmPositiveOnly mode a negative MinValue is forced to 0.
//
// Typical usage:
//   HmiLabel1.InputMode := kmDecimal;
//   HmiLabel1.MinValue  := -50;
//   HmiLabel1.MaxValue  := 150;
//   HmiLabel1.OnAccept  := @HmiLabel1Accept;
//   ...
//   procedure TForm1.HmiLabel1Accept(Sender: TObject);
//   begin
//     NewSetpoint := HmiLabel1.Value;   // the confirmed output value
//   end;
//
// How it works:
//   - The keypad panel is NOT created in the constructor, because the
//     label has no Parent yet at that point. It is built lazily on the
//     first click (see ShowKeypad / BuildKeypadPanel).
//   - The panel is placed on the parent FORM (not on the label's own
//     parent) so it is never clipped by a container like a TPanel/TGroupBox.
//   - Only one keypad can be open at a time (tracked by GActiveKeypad).
// ============================================================

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Controls, StdCtrls, ExtCtrls, Forms, Graphics, LCLType;

type
  // Selects which characters the keypad accepts
  TKeypadMode = (kmInteger, kmDecimal, kmPositiveOnly);

  THmiLabel = class(TLabel)
  private
    // --- Keypad UI objects (created lazily on first click) ---
    FKeypadPanel: TPanel;                 // container panel for the whole keypad
    FDisplayLabel: TLabel;                // shows the number being typed
    FMaxLabel: TLabel;                    // shows "Max: <value>"
    FMinLabel: TLabel;                    // shows "Min: <value>"
    FButtons: array[0..14] of TButton;    // 0..9 digits, 10 '.', 11 '-', 12 Clear, 13 OK, 14 Cancel

    // --- Property backing fields ---
    FInputMode: TKeypadMode;
    FMinValue: Double;
    FMaxValue: Double;
    FValue: Double;
    FOnAccept: TNotifyEvent;              // fired after a valid value is accepted
    FOnCancel: TNotifyEvent;              // fired when the keypad is cancelled/closed

    // --- Property setters ---
    procedure SetInputMode(AValue: TKeypadMode);
    procedure SetMinValue(AValue: Double);
    procedure SetMaxValue(AValue: Double);
    procedure SetValue(AValue: Double);

    // --- Number <-> text helpers (always use '.' as decimal separator) ---
    function  FormatNumber(V: Double): string;
    function  ParseNumber(const S: string; out V: Double): Boolean;

    // --- Keypad construction / layout / visibility ---
    procedure BuildKeypadPanel;
    procedure LayoutKeypadPanel;
    procedure PositionKeypadPanel(Host: TWinControl);
    procedure UpdateMinMaxLabels;
    procedure UpdateButtonStates;
    procedure ShowKeypad;
    procedure HideKeypad;

    // --- Keypad button handling and editing logic ---
    procedure NKeyClick(Sender: TObject);
    procedure AcceptValue;
    procedure CancelKeypad;
    procedure ClearDisplay;
    procedure AddDigit(const ADigit: string);
    procedure AddDecimal;
    procedure Negate;
  protected
    procedure Click; override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;

    destructor Destroy; override;
  published
    // Which characters the keypad allows
    property InputMode: TKeypadMode read FInputMode write SetInputMode default kmInteger;
    // Lowest accepted value (checked when OK is pressed)
    property MinValue: Double read FMinValue write SetMinValue;
    // Highest accepted value (checked when OK is pressed)
    property MaxValue: Double read FMaxValue write SetMaxValue;
    // Current value; setting it also updates the label's Caption
    property Value: Double read FValue write SetValue;
    // Fired after the user confirms a valid value with OK
    property OnAccept: TNotifyEvent read FOnAccept write FOnAccept;
    // Fired when the user presses Cancel (or another keypad takes over)
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
  end;

// Registers the component in the Lazarus IDE palette
procedure Register;

implementation

const
  //  (0|0)
  // Button display order (the number is the button's Tag).
  // Visual layout, row by row, 3 buttons per row:
  //  7 8 9 / 4 5 6 / 1 2 3 / . 0 - / Clear OK Cancel
  KeyOrder : array[0..14] of Integer = (7, 8, 9, 4, 5, 6, 1, 2, 3, 10, 0, 11, 12, 13, 14);
  // Maximum number of characters allowed on the keypad display
  MaxDisplayLen = 10;

  var
  // The label whose keypad is currently open (nil = none open).
  // Used to make sure only one keypad is visible at a time.
  GActiveKeypad: THmiLabel = nil;
procedure Register;
begin
  RegisterComponents('LAZ_HMI', [THmiLabel]);
end;

// Fixed format settings: always use '.' as the decimal separator,
// independent of the Windows regional/language settings.
function InvariantFS: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
end;

{ ------ Constructor ---------   }

constructor THmiLabel.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // Default property values
  FInputMode := kmInteger;
  FMinValue := 0;
  FMaxValue := 999999;
  FValue := 0;
  // The keypad panel is NOT built here because the Parent is not known yet;
  // it is built on the first click instead.
end;

{ ---------- Helpers ---------- }

// Converts a number to text using '.' as the decimal separator
function THmiLabel.FormatNumber(V: Double): string;
begin
  Result := FloatToStr(V, InvariantFS);
end;

// Converts text to a number using '.' as the decimal separator.
// Returns False if the text is not a valid number.
function THmiLabel.ParseNumber(const S: string; out V: Double): Boolean;
begin
  Result := TryStrToFloat(S, V, InvariantFS);
end;

{ ---------- Properties ---------- }

// Changing the mode enables/disables the '.' and '-' buttons
procedure THmiLabel.SetInputMode(AValue: TKeypadMode);
begin
  if FInputMode = AValue then Exit;
  FInputMode := AValue;
  UpdateButtonStates;
end;

procedure THmiLabel.SetMinValue(AValue: Double);
begin
  if FMinValue = AValue then Exit;
  FMinValue := AValue;
  UpdateMinMaxLabels;
end;

procedure THmiLabel.SetMaxValue(AValue: Double);
begin
  if FMaxValue = AValue then Exit;
  FMaxValue := AValue;
  UpdateMinMaxLabels;
end;

// Used for the initial value or when the value is changed from code:
// the Caption is kept in sync with the value.
// Note: no Min/Max range check is done here (only OK on the keypad checks it).
procedure THmiLabel.SetValue(AValue: Double);
begin
  FValue := AValue;
  Caption := FormatNumber(FValue);
end;

{ ---------- Build ---------- }

// Creates the keypad panel and all of its child controls.
// Called once, on the first click.
procedure THmiLabel.BuildKeypadPanel;
var
  i: Integer;
begin
  // Panel owner = Self, so it is freed automatically when this component is destroyed
  FKeypadPanel := TPanel.Create(Self);
  FKeypadPanel.Visible := False;
  FKeypadPanel.Caption := '';
  FKeypadPanel.BorderStyle:=bsSingle;
  FKeypadPanel.BevelOuter := bvRaised;
  FKeypadPanel.BevelInner:=bvLowered;
  //FKeypadPanel.BevelWidth:=2;
  FKeypadPanel.BevelColor:= clWhite;
  FKeypadPanel.BringToFront;

  // Display area: shows the number being typed
  FDisplayLabel := TLabel.Create(FKeypadPanel);
  FDisplayLabel.Parent := FKeypadPanel;
  FDisplayLabel.Caption := '';
  FDisplayLabel.Alignment := taCenter;
  FDisplayLabel.AutoSize := False;
  FDisplayLabel.Transparent:=false;
  FDisplayLabel.Color :=clSkyBlue ;
  FDisplayLabel.BringToFront;

  // Labels that show the allowed range
  FMaxLabel := TLabel.Create(FKeypadPanel);
  FMaxLabel.Parent := FKeypadPanel;
  FMaxLabel.BringToFront;

  FMinLabel := TLabel.Create(FKeypadPanel);
  FMinLabel.Parent := FKeypadPanel;
  FMinLabel.BringToFront;

  // Create the 15 keypad buttons; the Tag identifies which key it is
  for i := 0 to 14 do
  begin
    FButtons[i] := TButton.Create(FKeypadPanel);
    FButtons[i].Parent := FKeypadPanel;
    FButtons[i].Tag := i;
    FButtons[i].OnClick := @NKeyClick;
    FButtons[i].BringToFront;
    // Intentionally no Name is assigned, to avoid component name conflicts
  end;

  // Button captions: 0..9 are digits, the rest are special keys
  for i := 0 to 14 do
  begin
  FButtons[i].Caption := IntToStr(i);
  FButtons[i].Font.Style := [fsBold]
  //FButtons[i].Default:=true;
  end;
  FButtons[10].Caption := '.';
  FButtons[11].Caption := '-';
  FButtons[12].Caption := 'Clear';
  FButtons[13].Caption := 'OK';
  //FButtons[14].Caption := 'Cancel';
  FButtons[14].Caption := 'Exit';
  FButtons[10].font.Size:=20;
  FButtons[11].font.Size:=20;
  LayoutKeypadPanel;
  UpdateMinMaxLabels;
  UpdateButtonStates;
end;

{ ------ Layout -------- }

// Sets the size of the panel and the position/size of every control inside it
procedure THmiLabel.LayoutKeypadPanel;
var
  pos, Row, Col: Integer;
  BtnW, BtnH, GapX, GapY, StartX, StartY: Integer;
begin
  FKeypadPanel.Width := 260;
  FKeypadPanel.Height := 340;
  // *FKeypadPanel.Width := 300;
  // *FKeypadPanel.Height :=380 ;


  // Number-display at top of the panel
  FDisplayLabel.SetBounds(10, 10, 240, 30);
  // *FDisplayLabel.SetBounds(10, 10, 280, 30);
  FDisplayLabel.Font.Size := 14;
  FDisplayLabel.Font.Style := [fsBold];

  // Range labels under the display (Min on left, Max on right)
  FMinLabel.SetBounds(10, 45, 120, 20);
  FMaxLabel.SetBounds (130, 45, 120, 20);
   //  (0|0)
  // Button grid geometry
  BtnW := 75;
  BtnH := 45;
  // *BtnW := 90;
 // *BtnH := 55;

  GapX := 5;
  GapY := 5;
  StartX := 10;
  StartY := 75;

  // Place the buttons in a 3-column grid following KeyOrder
  for pos := 0 to 14 do
  begin
    Col := pos mod 3;
    Row := pos div 3;
    FButtons[KeyOrder[pos]].SetBounds(
      StartX + Col * (BtnW + GapX),
      StartY + Row * (BtnH + GapY),
      BtnW, BtnH);
  end;
end;

{ ---------- Position ---------- }

// Decides where the keypad panel appears on the host form:
//   - horizontally centered on the label,
//   - below the label if the label is in the top half of the form,
//     otherwise above it,
//   - always clamped so the panel stays fully inside the form.
procedure THmiLabel.PositionKeypadPanel(Host: TWinControl);
var
  FormW, FormH, LabelCX, LabelCY: Integer;
  NewLeft, NewTop: Integer;
  Pt: TPoint;
begin
  FormW := Host.ClientWidth;
  FormH := Host.ClientHeight;

  // Label position relative to the Host (form), even if the label
  // is nested inside a Panel or GroupBox
  Pt := Host.ScreenToClient(ClientToScreen(Point(0, 0)));
  LabelCX := Pt.X + Width div 2;
  LabelCY := Pt.Y + Height div 2;

  // Horizontal: center the panel on the label
  NewLeft := LabelCX - FKeypadPanel.Width div 2;

  // Vertical: label in the top half -> panel below it; otherwise above it
  if LabelCY < FormH div 2 then
    NewTop := Pt.Y + Height + 5
  else
    NewTop := Pt.Y - FKeypadPanel.Height - 5;

  // Clamp to the form area (check the far edge first, then the near edge,
  // so the position can never end up negative)
  if NewLeft + FKeypadPanel.Width > FormW then
    NewLeft := FormW - FKeypadPanel.Width;
  if NewLeft < 0 then NewLeft := 0;
  if NewTop + FKeypadPanel.Height > FormH then
    NewTop := FormH - FKeypadPanel.Height;
  if NewTop < 0 then NewTop := 0;

  FKeypadPanel.Left := NewLeft;
  FKeypadPanel.Top := NewTop;
end;

// Refreshes the "Min:" / "Max:" captions on the keypad.
// (the recursive call then simply refreshes the captions).
procedure THmiLabel.UpdateMinMaxLabels;
begin
  // In kmPositiveOnly mode a negative MinValue is forced to 0 first
          if (FInputMode = kmPositiveOnly) then
          begin
            if FMinValue<0 then
            begin
            FMinValue:=0 ;
            end;
          end;


  if Assigned(FMaxLabel) then
    FMaxLabel.Caption := 'Max: ' + FormatNumber(FMaxValue);
  if Assigned(FMinLabel) then
    FMinLabel.Caption := 'Min: ' + FormatNumber(FMinValue);
end;

// The '.' button is enabled only in kmDecimal mode;
// the '-' button is enabled in every mode except kmPositiveOnly.
procedure THmiLabel.UpdateButtonStates;
begin
  if FKeypadPanel = nil then Exit;
  FButtons[10].Enabled := (FInputMode = kmDecimal);
  FButtons[11].Enabled := (FInputMode <> kmPositiveOnly);
end;

{ ------- Events ---------- }

// Clicking the label opens the keypad
procedure THmiLabel.Click;
begin
  inherited Click;       // keeps the user's own OnClick handler working
  ShowKeypad;
end;

// Common handler for all keypad buttons; the button's Tag selects the action
procedure THmiLabel.NKeyClick(Sender: TObject);
var
  T: Integer;
begin
  if not (Sender is TButton) then Exit;
  T := TButton(Sender).Tag;
  case T of
    0..9: AddDigit(IntToStr(T));   // digit keys
    10:   AddDecimal;              // '.'
    11:   Negate;                  // '-'
    12:   ClearDisplay;            // Clear
    13:   AcceptValue;             // OK
    14:   CancelKeypad;            // Cancel
  end;
end;

{ -------- Logic ------ }

// Appends a digit to the display, replacing a lone leading zero
// ('0' -> digit, '-0' -> '-digit') and respecting MaxDisplayLen
procedure THmiLabel.AddDigit(const ADigit: string);
var
  S: string;
begin
  S := FDisplayLabel.Caption;
  if Length(S) >= MaxDisplayLen then Exit;
  if S = '0' then
    S := ADigit
  else if S = '-0' then
    S := '-' + ADigit
  else
    S := S + ADigit;
  FDisplayLabel.Caption := S;
  FDisplayLabel.Font.Color := clWindowText;   // clear any previous error (red) state
end;

// Adds a decimal point (kmDecimal only, at most one per number).
// An empty display becomes '0.' and '-' becomes '-0.'
procedure THmiLabel.AddDecimal;
var
  S: string;
begin
  if FInputMode <> kmDecimal then Exit;
  S := FDisplayLabel.Caption;
  if Pos('.', S) > 0 then Exit;
  if Length(S) >= MaxDisplayLen then Exit;
  if S = '' then
    S := '0.'
  else if S = '-' then
    S := '-0.'
  else
    S := S + '.';
  FDisplayLabel.Caption := S;
end;

// Toggles the minus sign at the start of the display (not in kmPositiveOnly)
procedure THmiLabel.Negate;
var
  S: string;
begin
  if FInputMode = kmPositiveOnly then Exit;
  S := FDisplayLabel.Caption;
  if (S <> '') and (S[1] = '-') then
    Delete(S, 1, 1)
  else
    S := '-' + S;
  FDisplayLabel.Caption := S;
end;

// Clears the display and resets the text color
procedure THmiLabel.ClearDisplay;
begin
  FDisplayLabel.Caption := '';
  FDisplayLabel.Font.Color := clWindowText;
end;

// Validates the typed text and, if valid, stores it as the new value.
// On any validation failure the display turns red and the keypad stays open.
procedure THmiLabel.AcceptValue;
var
  V: Double;
  S: string;
begin
  S := FDisplayLabel.Caption;
  if S = '' then Exit;          // nothing typed yet

  // Text is not a valid number (e.g. just '-' or '0.')
  if not ParseNumber(S, V) then
  begin
    FDisplayLabel.Font.Color := clRed;
    Exit;
  end;

  // Negative numbers are not allowed in kmPositiveOnly mode
  if (FInputMode = kmPositiveOnly) and (V < 0) then
  begin
    FDisplayLabel.Font.Color := clRed;
    Exit;
  end;

  // Value must be inside [MinValue, MaxValue]
  if (V < FMinValue) or (V > FMaxValue) then
  begin
    FDisplayLabel.Font.Color := clRed;
    Exit;
  end;

  // All checks passed: store the value and close the keypad
  FDisplayLabel.Font.Color := clWindowText;
  SetValue(V);                 // updates both Value and Caption
  HideKeypad;
  if Assigned(FOnAccept) then FOnAccept(Self);
end;

// Closes the keypad without changing the value and fires OnCancel
procedure THmiLabel.CancelKeypad;
begin
  HideKeypad;
  if Assigned(FOnCancel) then FOnCancel(Self);
end;

{ ---------- Notification ---------- }

// Called when an owned component is removed. If our keypad panel was freed
// (its children are freed with it), clear all the pointers to avoid
// dangling references.
procedure THmiLabel.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FKeypadPanel) then
  begin
    // Panel (and its children) have been freed; reset the pointers
    FKeypadPanel := nil;
    FDisplayLabel := nil;
    FMaxLabel := nil;
    FMinLabel := nil;
    FillChar(FButtons, SizeOf(FButtons), 0);
  end;
end;

// Opens the keypad: builds it if needed, resets the display,
// positions it near the label and shows it on top of other controls.
 procedure THmiLabel.ShowKeypad;
var
  Host: TWinControl;
begin
  // Do not show the keypad at design time (inside the Lazarus form designer)
  if csDesigning in ComponentState then Exit;

  // The panel is placed on the form itself so it is not clipped
  Host := GetParentForm(Self);
  if Host = nil then Host := Parent;
  if Host = nil then Exit;

  // If another label's keypad is open, close it first
  if (GActiveKeypad <> nil) and (GActiveKeypad <> Self) then
    GActiveKeypad.CancelKeypad;

  // Lazy creation on first use
  if FKeypadPanel = nil then BuildKeypadPanel;

  FKeypadPanel.Parent := Host;
  FDisplayLabel.Caption := '';
  FDisplayLabel.Font.Color := clWindowText;
  UpdateMinMaxLabels;
  UpdateButtonStates;
  PositionKeypadPanel(Host);
  FKeypadPanel.Visible := True;
  FKeypadPanel.BringToFront;

  // Remember that this label owns the currently open keypad
  GActiveKeypad := Self;
end;

// Hides the keypad and releases the "active keypad" marker if it is ours
procedure THmiLabel.HideKeypad;
begin
  if Assigned(FKeypadPanel) then
    FKeypadPanel.Visible := False;
  if GActiveKeypad = Self then
    GActiveKeypad := nil;
end;

destructor THmiLabel.Destroy;
begin
  // If we are destroyed while our keypad is open, make sure the global
  // pointer does not keep pointing to a freed object
  if GActiveKeypad = Self then
    GActiveKeypad := nil;
  inherited Destroy;
end;

end.
