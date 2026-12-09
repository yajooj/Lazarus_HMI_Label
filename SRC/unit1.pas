unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  HmiLabel;

type

  { TForm1 }

  TForm1 = class(TForm)
    Label1: TLabel;
    Label2: TLabel;
    Label3: TLabel;

    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);

  private
     FKP1: THmiLabel;
     FKP2: THmiLabel;
     FKP3: THmiLabel;
  procedure KPAccept(Sender: TObject);
  public

  end;

var
  Form1: TForm1;

implementation

{$R *.lfm}

{ TForm1 }

procedure TForm1.FormCreate(Sender: TObject);
begin

  FKP1 := THmiLabel.Create(Self);
  FKP1.Parent := Self;
  FKP1.OnAccept := @KPAccept;
//----------------------------------------
  FKP2 := THmiLabel.Create(Self);
  FKP2.Parent := Self;
  FKP2.OnAccept := @KPAccept;
 //--------------------------------------
  FKP3 := THmiLabel.Create(Self);
  FKP3.Parent := Self;
  FKP3.OnAccept := @KPAccept;
end;

procedure TForm1.FormShow(Sender: TObject);
begin
  form1.WindowState:=wsFullScreen;
  //-----------------------------------------
  FKP1.Transparent:=false;
  FKP1.Color:=clNavy;
  FKP1.font.Color:=clAqua;
  FKP1.AutoSize:=false;
  FKP1.SetBounds(20, 20, 200, 50);
  FKP1.InputMode := kmInteger;
  FKP1.MinValue := -100;
  FKP1.MaxValue := 100;
  FKP1.Value := -1;
  FKP1.Font.Size:=16;
  FKP1.Alignment:=taCenter;
//----------------------------------------
  FKP2.Transparent:=false;
  FKP2.Color:=clNavy;
  FKP2.font.Color:=clAqua;
  FKP2.AutoSize:=false;
  FKP2.SetBounds((width-250), 20, 200, 50);
  FKP2.InputMode := kmPositiveOnly;
  FKP2.MinValue := -10;  //error input num because (InputMode := kmPositiveOnly;) so it set to zero automatic
  FKP2.MaxValue := 9999999999;
  FKP2.Value := 1;
  FKP2.Font.Size:=16;
  FKP2.Alignment:=taCenter;
  FKP2.OnAccept := @KPAccept;
 //--------------------------------------
  FKP3.Transparent:=false;
  FKP3.Color:=clNavy;
  FKP3.font.Color:=clAqua;
  FKP3.AutoSize:=false;
  FKP3.SetBounds(700, (height-70), 200, 50);
  FKP3.InputMode := kmDecimal;
  FKP3.MinValue := -3.14;
  FKP3.MaxValue := 69.1234599;
  FKP3.Value := 3.14;
  FKP3.Font.Size:=16;
  FKP3.Alignment:=taCenter;

end;


procedure TForm1.KPAccept(Sender: TObject);
begin
  label1.Caption := 'Value = ' + FloatToStr(FKP1.Value);
  label2.Caption := 'Value = ' + FloatToStr(FKP2.Value);
  label3.Caption := 'Value = ' + FloatToStr(FKP3.Value);
end;

end.

