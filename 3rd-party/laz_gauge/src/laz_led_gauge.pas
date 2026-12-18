unit laz_led_gauge;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, Controls;

type
  TLazLedStyle = (lsFlat, lsRounded, lsSegmented);

  TLazLedGauge = class(TGraphicControl)
  private
    FMinValue: Integer;
    FMaxValue: Integer;
    FPosition: Integer;
    FWarnThreshold: Integer;
    FPeakValue: Integer;
    FBarColor: TColor;
    FWarnColor: TColor;
    FBackColor: TColor;
    FBorderColor: TColor;
    FShowPercent: Boolean;
    FStyle: TLazLedStyle;
    FOnThresholdReached: TNotifyEvent;

    procedure SetMinValue(AValue: Integer);
    procedure SetMaxValue(AValue: Integer);
    procedure SetPosition(AValue: Integer);
    procedure SetWarnThreshold(AValue: Integer);
    procedure SetBarColor(AValue: TColor);
    procedure SetWarnColor(AValue: TColor);
    procedure SetBackColor(AValue: TColor);
    procedure SetBorderColor(AValue: TColor);
    procedure SetShowPercent(AValue: Boolean);
    procedure SetStyle(AValue: TLazLedStyle);
  protected
    procedure Paint; override;
  public
    constructor Create(AOwner: TComponent); override;
    function PeakValue: Integer;
    procedure ResetPeak;
  published
    property Align;
    property Anchors;
    property BorderSpacing;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentFont;
    property ParentShowHint;
    property ShowHint;
    property Visible;

    property MinValue: Integer read FMinValue write SetMinValue default 0;
    property MaxValue: Integer read FMaxValue write SetMaxValue default 100;
    property Position: Integer read FPosition write SetPosition default 0;
    property WarnThreshold: Integer read FWarnThreshold write SetWarnThreshold default 80;
    property BarColor: TColor read FBarColor write SetBarColor default $0081B910;
    property WarnColor: TColor read FWarnColor write SetWarnColor default $00263CDC;
    property BackColor: TColor read FBackColor write SetBackColor default $0028221E;
    property BorderColor: TColor read FBorderColor write SetBorderColor default $0060554E;
    property ShowPercent: Boolean read FShowPercent write SetShowPercent default True;
    property Style: TLazLedStyle read FStyle write SetStyle default lsSegmented;

    property OnClick;
    property OnDblClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnThresholdReached: TNotifyEvent read FOnThresholdReached write FOnThresholdReached;
  end;

implementation

constructor TLazLedGauge.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  SetInitialBounds(0, 0, 220, 24);
  FMinValue := 0;
  FMaxValue := 100;
  FPosition := 0;
  FWarnThreshold := 80;
  FPeakValue := 0;
  FBarColor := $0081B910;     // emerald green (BGR)
  FWarnColor := $00263CDC;    // alert red (BGR)
  FBackColor := $0028221E;    // dark slate (BGR)
  FBorderColor := $0060554E;
  FShowPercent := True;
  FStyle := lsSegmented;
  Font.Color := clWhite;
end;

function TLazLedGauge.PeakValue: Integer;
begin
  Result := FPeakValue;
end;

procedure TLazLedGauge.ResetPeak;
begin
  FPeakValue := FPosition;
  Invalidate;
end;

procedure TLazLedGauge.SetMinValue(AValue: Integer);
begin
  if FMinValue = AValue then Exit;
  FMinValue := AValue;
  if FPosition < FMinValue then FPosition := FMinValue;
  if FPeakValue < FMinValue then FPeakValue := FMinValue;
  Invalidate;
end;

procedure TLazLedGauge.SetMaxValue(AValue: Integer);
begin
  if FMaxValue = AValue then Exit;
  FMaxValue := AValue;
  if FPosition > FMaxValue then FPosition := FMaxValue;
  Invalidate;
end;

procedure TLazLedGauge.SetPosition(AValue: Integer);
var
  OldPos: Integer;
begin
  if AValue < FMinValue then AValue := FMinValue;
  if AValue > FMaxValue then AValue := FMaxValue;
  if FPosition = AValue then Exit;
  OldPos := FPosition;
  FPosition := AValue;
  if FPosition > FPeakValue then
    FPeakValue := FPosition;
  Invalidate;
  if (FPosition >= FWarnThreshold) and (OldPos < FWarnThreshold) and Assigned(FOnThresholdReached) then
    FOnThresholdReached(Self);
end;

procedure TLazLedGauge.SetWarnThreshold(AValue: Integer);
begin
  if FWarnThreshold = AValue then Exit;
  FWarnThreshold := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetBarColor(AValue: TColor);
begin
  if FBarColor = AValue then Exit;
  FBarColor := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetWarnColor(AValue: TColor);
begin
  if FWarnColor = AValue then Exit;
  FWarnColor := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetBackColor(AValue: TColor);
begin
  if FBackColor = AValue then Exit;
  FBackColor := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetBorderColor(AValue: TColor);
begin
  if FBorderColor = AValue then Exit;
  FBorderColor := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetShowPercent(AValue: Boolean);
begin
  if FShowPercent = AValue then Exit;
  FShowPercent := AValue;
  Invalidate;
end;

procedure TLazLedGauge.SetStyle(AValue: TLazLedStyle);
begin
  if FStyle = AValue then Exit;
  FStyle := AValue;
  Invalidate;
end;

procedure TLazLedGauge.Paint;
var
  Span: Int64;
  InnerW, InnerH, FillW, PeakX, SegCount, SegW, Gap, I, SegX: Integer;
  Ratio, PeakRatio: Double;
  ActiveCol: TColor;
  PctText: string;
  TW, TH: Integer;
begin
  // Background & border
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := FBackColor;
  Canvas.Pen.Style := psSolid;
  Canvas.Pen.Color := FBorderColor;
  if FStyle = lsRounded then
    Canvas.RoundRect(0, 0, Width, Height, 8, 8)
  else
    Canvas.Rectangle(0, 0, Width, Height);

  Span := Int64(FMaxValue) - Int64(FMinValue);
  if Span <= 0 then Span := 1;
  Ratio := (Int64(FPosition) - Int64(FMinValue)) / Span;
  if Ratio < 0.0 then Ratio := 0.0;
  if Ratio > 1.0 then Ratio := 1.0;

  InnerW := Width - 4;
  InnerH := Height - 4;
  if (InnerW <= 0) or (InnerH <= 0) then Exit;

  if FPosition >= FWarnThreshold then
    ActiveCol := FWarnColor
  else
    ActiveCol := FBarColor;

  FillW := Round(InnerW * Ratio);
  if FStyle = lsSegmented then
  begin
    SegCount := 20;
    Gap := 2;
    SegW := (InnerW - Gap * (SegCount - 1)) div SegCount;
    if SegW < 2 then SegW := 2;
    Canvas.Pen.Style := psClear;
    for I := 0 to SegCount - 1 do
    begin
      SegX := 2 + I * (SegW + Gap);
      if (SegX + SegW) > (Width - 2) then Break;
      if ((I + 1) / SegCount) <= (Ratio + 0.0001) then
      begin
        if (FMinValue + Round(Span * ((I + 1) / SegCount))) >= FWarnThreshold then
          Canvas.Brush.Color := FWarnColor
        else
          Canvas.Brush.Color := FBarColor;
      end
      else
        Canvas.Brush.Color := $003C342E;
      Canvas.Rectangle(SegX, 3, SegX + SegW, Height - 3);
    end;
  end
  else if FillW > 0 then
  begin
    Canvas.Brush.Color := ActiveCol;
    Canvas.Pen.Style := psClear;
    if FStyle = lsRounded then
      Canvas.RoundRect(2, 2, 2 + FillW, Height - 2, 6, 6)
    else
      Canvas.Rectangle(2, 2, 2 + FillW, Height - 2);
  end;

  // Peak-hold vertical marker
  PeakRatio := (FPeakValue - FMinValue) / Span;
  if PeakRatio > 0.01 then
  begin
    PeakX := 2 + Round(InnerW * PeakRatio);
    if PeakX >= Width - 3 then PeakX := Width - 3;
    Canvas.Pen.Style := psSolid;
    Canvas.Pen.Color := clYellow;
    Canvas.MoveTo(PeakX, 2);
    Canvas.LineTo(PeakX, Height - 2);
  end;

  // Optional centered percentage text
  if FShowPercent then
  begin
    PctText := IntToStr(Round(Ratio * 100)) + '%';
    Canvas.Font.Assign(Font);
    Canvas.Brush.Style := bsClear;
    TW := Canvas.TextWidth(PctText);
    TH := Canvas.TextHeight(PctText);
    Canvas.TextOut((Width - TW) div 2, (Height - TH) div 2, PctText);
  end;
end;

end.
