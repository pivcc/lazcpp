unit laz_rtti;

{$mode objfpc}{$H+}
{$IFDEF LCLCocoa}{$modeswitch objectivec1}{$ENDIF}
{$I laz_abi.inc}
{$IFDEF LAZ_USE_GENERATED_FEATURES}{$I laz_active_features.inc}{$ELSE}{$I laz_features.inc}{$ENDIF}

interface

uses
  Classes, SysUtils, TypInfo, laz_types;

function ResolvePropPath(Root: TObject; const Path: string;
  out Target: TObject; out PropInfo: PPropInfo): Boolean;

function laz_prop_exists(Obj: TLazHandle; PropPath: PChar): Int32; LAZ_CALL;
function laz_prop_get_int(Obj: TLazHandle; PropPath: PChar; OutVal: PInt64): Int32; LAZ_CALL;
function laz_prop_set_int(Obj: TLazHandle; PropPath: PChar; Value: Int64): Int32; LAZ_CALL;
function laz_prop_get_float(Obj: TLazHandle; PropPath: PChar; OutVal: PDouble): Int32; LAZ_CALL;
function laz_prop_set_float(Obj: TLazHandle; PropPath: PChar; Value: Double): Int32; LAZ_CALL;
function laz_prop_get_str(Obj: TLazHandle; PropPath: PChar): PChar; LAZ_CALL;
function laz_prop_set_str(Obj: TLazHandle; PropPath: PChar; Value: PChar): Int32; LAZ_CALL;
function laz_prop_get_obj(Obj: TLazHandle; PropPath: PChar): TLazHandle; LAZ_CALL;
function laz_prop_set_obj(Obj: TLazHandle; PropPath: PChar; Value: TLazHandle): Int32; LAZ_CALL;
{$IFDEF LCLGTK3}
procedure LazGtk3InstallCompactCss;
{$ENDIF}

implementation

uses
  Controls, Forms, ExtCtrls, ComCtrls, StdCtrls, Graphics, InterfaceBase, LCLIntf, laz_ops
  {$IFDEF LCLQT5}, LCLVersion, qt5, qtwidgets{$ENDIF}
  {$IFDEF LCLQT6}, qt6, qtwidgets{$ENDIF}
  {$IFDEF LCLGTK2}, BaseUnix, Gtk2, GLib2{$ENDIF}
  {$IFDEF LCLCocoa}, CocoaAll, cocoa_extra{$ENDIF}
  {$IFDEF LCLGTK3}, LCLVersion, LazGtk3, LazGdk3, LazGObject2, gtk3widgets{$IFNDEF LAZ_STATIC_LIB}{$IFDEF LAZ_FEAT_EXT}, Spin{$ENDIF}{$ENDIF}{$ENDIF}
  {$IFDEF LAZ_STATIC_LIB}, laz_static_hooks
  {$ELSE}{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}{$IFDEF LAZ_FEAT_TACHART}, IDEWindowIntf{$ENDIF}{$ENDIF}{$ENDIF};

type
  TGraphicControlAccess = class(TGraphicControl);
  TCustomLabelAccess = class(TCustomLabel);
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  TCustomListViewAccess = class(TCustomListView);
  {$ENDIF}

{$IFDEF LCLGTK2}
var
  GGtk2RcCaptured: Boolean = False;
  GOrigGtk2RcFiles: array of string;
  GGtk2DarkRcFile: string = '';

procedure LazGtk2ApplyDarkRc(Enable: Boolean);
var
  P: PPgchar;
  OrigPtrs: array of Pgchar;
  I, N: Integer;
  S, BaseDir, Candidate: string;
  Fd: cint;
  Written: TSsize;
  Attempt: Integer;
begin
  if gtk_settings_get_default() = nil then Exit;
  if not GGtk2RcCaptured then
  begin
    GGtk2RcCaptured := True;
    N := 0;
    P := gtk_rc_get_default_files();
    if P <> nil then
    begin
      while P[N] <> nil do Inc(N);
      SetLength(GOrigGtk2RcFiles, N);
      for I := 0 to N - 1 do
        GOrigGtk2RcFiles[I] := string(P[I]);
    end;
  end;

  SetLength(OrigPtrs, Length(GOrigGtk2RcFiles) + 1);
  for I := 0 to High(GOrigGtk2RcFiles) do
    OrigPtrs[I] := Pgchar(PAnsiChar(GOrigGtk2RcFiles[I]));
  OrigPtrs[Length(GOrigGtk2RcFiles)] := nil;
  gtk_rc_set_default_files(@OrigPtrs[0]);

  if Enable then
  begin
    if GGtk2DarkRcFile = '' then
    begin
      BaseDir := GetEnvironmentVariable('XDG_RUNTIME_DIR');
      if (BaseDir = '') or (not DirectoryExists(BaseDir)) then
        BaseDir := GetTempDir(False);
      BaseDir := IncludeTrailingPathDelimiter(BaseDir);
      S :=
        'style "lazcpp_dark" {' + LineEnding +
        '  bg[NORMAL]      = "#1E2026"' + LineEnding +
        '  bg[PRELIGHT]    = "#343844"' + LineEnding +
        '  bg[ACTIVE]      = "#262931"' + LineEnding +
        '  bg[SELECTED]    = "#2D5C9C"' + LineEnding +
        '  bg[INSENSITIVE] = "#1E2026"' + LineEnding +
        '  base[NORMAL]    = "#181A20"' + LineEnding +
        '  base[ACTIVE]    = "#262931"' + LineEnding +
        '  base[SELECTED]  = "#2D5C9C"' + LineEnding +
        '  base[INSENSITIVE] = "#1E2026"' + LineEnding +
        '  fg[NORMAL]      = "#E4E7EE"' + LineEnding +
        '  fg[PRELIGHT]    = "#FFFFFF"' + LineEnding +
        '  fg[ACTIVE]      = "#E4E7EE"' + LineEnding +
        '  fg[SELECTED]    = "#FFFFFF"' + LineEnding +
        '  fg[INSENSITIVE] = "#7A8294"' + LineEnding +
        '  text[NORMAL]    = "#E4E7EE"' + LineEnding +
        '  text[PRELIGHT]  = "#FFFFFF"' + LineEnding +
        '  text[ACTIVE]    = "#E4E7EE"' + LineEnding +
        '  text[SELECTED]  = "#FFFFFF"' + LineEnding +
        '  text[INSENSITIVE] = "#7A8294"' + LineEnding +
        '}' + LineEnding +
        'style "lazcpp_dark_scroll" = "lazcpp_dark" {' + LineEnding +
        '  bg[NORMAL]      = "#3A3F4C"' + LineEnding +
        '  bg[PRELIGHT]    = "#505768"' + LineEnding +
        '  bg[ACTIVE]      = "#181A20"' + LineEnding +
        '}' + LineEnding +
        'style "lazcpp_dark_tab" = "lazcpp_dark" {' + LineEnding +
        '  bg[NORMAL]      = "#262931"' + LineEnding +
        '  bg[ACTIVE]      = "#1E2026"' + LineEnding +
        '}' + LineEnding +
        'class "GtkWidget" style : highest "lazcpp_dark"' + LineEnding +
        'class "GtkScrollbar" style : highest "lazcpp_dark_scroll"' + LineEnding +
        'class "GtkNotebook" style : highest "lazcpp_dark_tab"' + LineEnding;
      Fd := -1;
      Candidate := '';
      for Attempt := 0 to 15 do
      begin
        Candidate := BaseDir + 'lazcpp_dark_' + IntToStr(GetProcessID) + '_' +
          IntToStr(GetTickCount64) + '_' + IntToStr(Attempt) + '.gtkrc';
        Fd := FpOpen(Candidate, O_WRONLY or O_CREAT or O_EXCL, &600);
        if Fd >= 0 then Break;
      end;
      if Fd >= 0 then
      begin
        Written := FpWrite(Fd, S[1], Length(S));
        FpClose(Fd);
        if Written = Length(S) then
          GGtk2DarkRcFile := Candidate
        else
          DeleteFile(Candidate);
      end;
    end;
    if GGtk2DarkRcFile <> '' then
      gtk_rc_add_default_file(Pgchar(PAnsiChar(GGtk2DarkRcFile)));
  end;

  gtk_rc_reparse_all_for_settings(gtk_settings_get_default(), True);
  gtk_rc_reset_styles(gtk_settings_get_default());
end;
{$ENDIF}

{$IFDEF LCLGTK3}
var
  GGtk3CompactProvider: PGtkCssProvider = nil;
  GGtk3DarkProvider: PGtkCssProvider = nil;

procedure LazGtk3InstallCompactCss;
var
  S: string;
begin
  try
    if (GGtk3CompactProvider = nil) and (gdk_screen_get_default() <> nil) then
    begin
      GGtk3CompactProvider := gtk_css_provider_new();
      S :=
        'entry, spinbutton, combobox button, button { min-height: 0; min-width: 0; padding-top: 1px; padding-bottom: 1px; }' + LineEnding +
        'spinbutton > entry, spinbutton > button { min-height: 0; min-width: 0; padding-top: 0; padding-bottom: 0; }' + LineEnding +
        'notebook > header tab { min-height: 0; padding: 4px 10px; }';
      gtk_css_provider_load_from_data(GGtk3CompactProvider, PAnsiChar(S), Length(S), nil);
      gtk_style_context_add_provider_for_screen(
        gdk_screen_get_default(), PGtkStyleProvider(GGtk3CompactProvider), 600);
    end;
  except
  end;
end;
{$ENDIF}

{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
var
  GOrigQtPalette: QPaletteH = nil;
  GQtDarkThemeState: Integer = -1; // -1=unset, 0=light, 1=dark

procedure ResetQtChildPalettes(Root: TObject; Pal: QPaletteH);
var
  I: Integer;
  WC: TWinControl;
  QtW: TQtWidget;
  LineEd: QLineEditH;
begin
  if (Root = nil) or (Pal = nil) or not (Root is TWinControl) then Exit;
  WC := TWinControl(Root);
  if WC.HandleAllocated and (WC.Handle <> 0) then
  begin
    QtW := TQtWidget(WC.Handle);
    if QtW is TQtAbstractSpinBox then
    begin
      if QtW.Widget <> nil then
        QWidget_setPalette(QtW.Widget, Pal);
      LineEd := TQtAbstractSpinBox(QtW).LineEdit;
      if LineEd <> nil then
        QWidget_setPalette(LineEd, Pal);
    end;
  end;
  for I := 0 to WC.ControlCount - 1 do
    ResetQtChildPalettes(WC.Controls[I], Pal);
end;

procedure ApplyQtDarkPalette(Enable: Boolean);
var
  Pal: QPaletteH;
  C: TQColor;

  procedure SetRole(Role: QPaletteColorRole; R, G, B: Integer);
  begin
    QColor_fromRgb(@C, R, G, B, 255);
    QPalette_setColor(Pal, Role, @C);
  end;
begin
  if QCoreApplication_instance() = nil then Exit;
  // Flush pending deleteLater() widgets before re-polishing palettes/stylesheets
  // so Qt5/Qt6 never calls QWidget::style() on a half-destroyed widget (chaos_fuzz step=107).
  if (Application = nil) or (Application.ModalLevel = 0) then
    QCoreApplication_sendPostedEvents(nil, Integer(QEventDeferredDelete));
  if GOrigQtPalette = nil then
  begin
    GOrigQtPalette := QPalette_Create();
    QApplication_palette(GOrigQtPalette, PAnsiChar(nil));
  end;
  if not Enable then
  begin
    if GOrigQtPalette <> nil then
      QApplication_setPalette(GOrigQtPalette);
    Exit;
  end;
  Pal := QPalette_Create();
  try
    SetRole(QPaletteWindow,          30,  32,  38);
    SetRole(QPaletteWindowText,     228, 231, 238);
    SetRole(QPaletteBase,            24,  26,  32);
    SetRole(QPaletteAlternateBase,   38,  41,  49);
    SetRole(QPaletteToolTipBase,     38,  41,  49);
    SetRole(QPaletteToolTipText,    228, 231, 238);
    SetRole(QPaletteText,           228, 231, 238);
    SetRole(QPaletteButton,          38,  41,  49);
    SetRole(QPaletteButtonText,     228, 231, 238);
    SetRole(QPaletteBrightText,     255, 255, 255);
    SetRole(QPaletteLight,           58,  63,  76);
    SetRole(QPaletteMidlight,        52,  56,  68);
    SetRole(QPaletteDark,            24,  26,  32);
    SetRole(QPaletteMid,             58,  63,  76);
    SetRole(QPaletteShadow,          18,  20,  25);
    SetRole(QPaletteHighlight,       45,  92, 156);
    SetRole(QPaletteHighlightedText, 255, 255, 255);
    QApplication_setPalette(Pal);
  finally
    QPalette_Destroy(Pal);
  end;
end;
{$ENDIF}

function TryGetPublicCanvas(Obj: TObject): TObject;
begin
  Result := nil;
  if Obj = nil then Exit;
  if Obj is TImage then
    Result := TImage(Obj).Canvas
  else if Obj is TGraphicControl then
    Result := TGraphicControlAccess(Obj).Canvas
  else if Obj is TCustomControl then
    Result := TCustomControl(Obj).Canvas
  else if Obj is TCustomForm then
    Result := TCustomForm(Obj).Canvas;
end;

function ResolvePropPathEx(Root: TObject; const Path: string;
  out PrevObj, Target: TObject; out PropInfo: PPropInfo): Boolean;
var
  Cur, Prev, NextObj: TObject;
  Rem, Seg: string;
  DotPos: SizeInt;
  Info: PPropInfo;
begin
  Result := False;
  PrevObj := nil;
  Target := nil;
  PropInfo := nil;
  if (Root = nil) or (Path = '') then
    Exit;

  Prev := nil;
  Cur := Root;
  Rem := Path;
  while True do
  begin
    DotPos := Pos('.', Rem);
    if DotPos = 0 then
    begin
      Info := GetPropInfo(Cur, Rem);
      if Info = nil then
        Exit;
      PrevObj := Prev;
      Target := Cur;
      PropInfo := Info;
      Exit(True);
    end;
    Seg := Copy(Rem, 1, DotPos - 1);
    Delete(Rem, 1, DotPos);
    if SameText(Seg, 'Canvas') then
    begin
      NextObj := TryGetPublicCanvas(Cur);
      if NextObj = nil then Exit;
      Prev := Cur;
      Cur := NextObj;
      Continue;
    end;
    Info := GetPropInfo(Cur, Seg);
    if (Info = nil) or (Info^.PropType^.Kind <> tkClass) then
      Exit;
    NextObj := GetObjectProp(Cur, Info);
    if NextObj = nil then
      Exit;
    Prev := Cur;
    Cur := NextObj;
  end;
end;

function ResolvePropPath(Root: TObject; const Path: string;
  out Target: TObject; out PropInfo: PPropInfo): Boolean;
var
  DummyPrev: TObject;
begin
  Result := ResolvePropPathEx(Root, Path, DummyPrev, Target, PropInfo);
end;

function laz_prop_exists(Obj: TLazHandle; PropPath: PChar): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
begin
  Result := 0;
  try
    if (Obj = nil) or (PropPath = nil) then Exit;
    if SameText(string(PropPath), 'Canvas') and (TryGetPublicCanvas(TObject(Obj)) <> nil) then
      Exit(1);
    if ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
      Result := 1;
  except
    Result := 0;
  end;
end;

function laz_prop_get_int(Obj: TLazHandle; PropPath: PChar; OutVal: PInt64): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  TD: PTypeData;
begin
  LazClearError;
  if OutVal <> nil then
    OutVal^ := 0;
  if (Obj = nil) or (PropPath = nil) or (OutVal = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_get_int: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    case Info^.PropType^.Kind of
      tkInteger:
        begin
          TD := GetTypeData(Info^.PropType);
          if (TD <> nil) and (TD^.OrdType = otULong) then
            OutVal^ := Int64(UInt32(GetOrdProp(Target, Info)))
          else
            OutVal^ := GetOrdProp(Target, Info);
        end;
      tkChar, tkEnumeration, tkSet, tkWChar, tkBool:
        OutVal^ := GetOrdProp(Target, Info);
      tkInt64, tkQWord:
        OutVal^ := GetInt64Prop(Target, Info);
    else
      LazSetError(LAZ_ERR_TYPE, 'Property is not ordinal: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function LazCheckLabelAutoSize(Lbl: TCustomLabel; const NewCaption: string;
  NewFontSize, NewFontHeight: Integer; NewAutoSize, NewWordWrap: Boolean; out ErrMsg: string): Boolean;
var
  I, CurLen, MaxRunLen: SizeInt;
  EffPt: Int64;
  IsBreak: Boolean;
begin
  Result := True;
  ErrMsg := '';
  if (Lbl = nil) or (not NewAutoSize) or (NewCaption = '') then
    Exit;
  MaxRunLen := 0;
  CurLen := 0;
  for I := 1 to Length(NewCaption) do
  begin
    IsBreak := (NewCaption[I] = #10) or (NewCaption[I] = #13) or
      (NewWordWrap and ((NewCaption[I] = ' ') or (NewCaption[I] = #9)));
    if IsBreak then
    begin
      if CurLen > MaxRunLen then MaxRunLen := CurLen;
      CurLen := 0;
    end
    else
      Inc(CurLen);
  end;
  if CurLen > MaxRunLen then MaxRunLen := CurLen;
  if NewFontSize <> 0 then
    EffPt := Abs(Int64(NewFontSize))
  else if NewFontHeight <> 0 then
    EffPt := (Abs(Int64(NewFontHeight)) * 72 + 95) div 96
  else
    EffPt := 12;
  if EffPt < 8 then EffPt := 8;
  // LCL TCustomLabel.CalculateSize does not clamp DrawText width/height (even
  // with WordWrap=True, an unbroken token can exceed 100000 px and trigger
  // RaiseGDBException SIGFPE in TControl.DoSetBounds).
  if ((MaxRunLen > 0) and (EffPt > 30000 div MaxRunLen)) or
     (NewWordWrap and (EffPt > 500000 div Length(NewCaption))) then
  begin
    ErrMsg := 'TLabel AutoSize text exceeds LCL safe bounds limit';
    Result := False;
  end;
end;

function laz_prop_set_int(Obj: TLazHandle; PropPath: PChar; Value: Int64): Int32; LAZ_CALL;
var
  PrevObj, Target: TObject;
  Info: PPropInfo;
  TD: PTypeData;
  ErrMsg: string;
  NewFontSize, NewFontHeight: Integer;
  FrameW, FrameH, CheckW, CheckH, Partner: Int64;
begin
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_set_int: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPathEx(TObject(Obj), string(PropPath), PrevObj, Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    case Info^.PropType^.Kind of
      tkInteger, tkChar, tkEnumeration, tkSet, tkWChar, tkBool:
        begin
          // LAB-29: Validate ordinal bounds before SetOrdProp so out-of-range enum ints
          // (e.g. TForm.Align = INT32_MAX) return LAZ_ERR_INVALID instead of crashing LCL.
          TD := GetTypeData(Info^.PropType);
          case Info^.PropType^.Kind of
            tkEnumeration:
              if (TD = nil) or (Value < TD^.MinValue) or (Value > TD^.MaxValue) then
              begin
                LazSetError(LAZ_ERR_INVALID, 'Enum value out of range for property ' + string(PropPath));
                Exit(LAZ_ERR_INVALID);
              end;
            tkChar:
              if (Value < 0) or (Value > 255) then
              begin
                LazSetError(LAZ_ERR_INVALID, 'Char value out of range for property ' + string(PropPath));
                Exit(LAZ_ERR_INVALID);
              end;
            tkWChar:
              if (Value < 0) or (Value > 65535) then
              begin
                LazSetError(LAZ_ERR_INVALID, 'WideChar value out of range for property ' + string(PropPath));
                Exit(LAZ_ERR_INVALID);
              end;
            tkInteger:
              begin
                // Preserve Low(LongInt)..High(LongWord) so unsigned-cast TColor values
                // like clBtnFace (0x8000000F) remain accepted; property-specific checks
                // below validate signed ranges for coordinates, dimensions, and TFont.
                if (Value < Low(LongInt)) or (Value > High(LongWord)) then
                begin
                  LazSetError(LAZ_ERR_INVALID, 'Ordinal value out of range for property ' + string(PropPath));
                  Exit(LAZ_ERR_INVALID);
                end;
                // LAB-31 (tightened in v1.5.3): Guard control/constraint bounds, coords,
                // pixel area (64 MP, blocks 4 GiB Qt QPixmap OOM), TFont size, and TLabel AutoSize SIGFPE.
                if Target is TControl then
                begin
                  if SameText(string(Info^.Name), 'Left') or SameText(string(Info^.Name), 'Top') then
                  begin
                    if (Value < -LAZ_MAX_CONTROL_COORD) or (Value > LAZ_MAX_CONTROL_COORD) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, 'Coordinate exceeds LCL safe range (-100000..100000) for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end
                  else if SameText(string(Info^.Name), 'Width') then
                  begin
                    if not LazCheckControlBounds(0, 0, Value, TControl(Target).Height, ErrMsg) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end
                  else if SameText(string(Info^.Name), 'Height') then
                  begin
                    if not LazCheckControlBounds(0, 0, TControl(Target).Width, Value, ErrMsg) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end
                  else if SameText(string(Info^.Name), 'ClientWidth') then
                  begin
                    FrameW := Int64(TControl(Target).Width) - Int64(TControl(Target).ClientWidth);
                    if FrameW < 0 then FrameW := 0;
                    CheckW := Value + FrameW;
                    if (not LazCheckControlBounds(0, 0, Value, TControl(Target).Height, ErrMsg)) or
                       (not LazCheckControlBounds(0, 0, CheckW, TControl(Target).Height, ErrMsg)) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end
                  else if SameText(string(Info^.Name), 'ClientHeight') then
                  begin
                    FrameH := Int64(TControl(Target).Height) - Int64(TControl(Target).ClientHeight);
                    if FrameH < 0 then FrameH := 0;
                    CheckH := Value + FrameH;
                    if (not LazCheckControlBounds(0, 0, TControl(Target).Width, Value, ErrMsg)) or
                       (not LazCheckControlBounds(0, 0, TControl(Target).Width, CheckH, ErrMsg)) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end;
                end
                else if Target is TSizeConstraints then
                begin
                  if SameText(string(Info^.Name), 'MinWidth') or
                     SameText(string(Info^.Name), 'MinHeight') or
                     SameText(string(Info^.Name), 'MaxWidth') or
                     SameText(string(Info^.Name), 'MaxHeight') then
                  begin
                    if (Value < 0) or (Value > LAZ_MAX_CONTROL_DIM) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, 'Constraint dimension exceeds LCL safe range (0..100000) for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                    if SameText(string(Info^.Name), 'MinWidth') then
                      Partner := TSizeConstraints(Target).MinHeight
                    else if SameText(string(Info^.Name), 'MinHeight') then
                      Partner := TSizeConstraints(Target).MinWidth
                    else if SameText(string(Info^.Name), 'MaxWidth') then
                      Partner := TSizeConstraints(Target).MaxHeight
                    else
                      Partner := TSizeConstraints(Target).MaxWidth;
                    if (Value > 0) and (Partner > 0) and (Value * Partner > LAZ_MAX_CONTROL_PIXELS) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, 'Constraint area exceeds safe pixel limit (64 MP) for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end;
                end
                else if (Target is TFont) and
                        (SameText(string(Info^.Name), 'Size') or SameText(string(Info^.Name), 'Height')) then
                begin
                  if (SameText(string(Info^.Name), 'Size') and (Abs(Value) > LAZ_MAX_FONT_SIZE)) or
                     (SameText(string(Info^.Name), 'Height') and (Abs(Value) > LAZ_MAX_FONT_HEIGHT)) then
                  begin
                    LazSetError(LAZ_ERR_INVALID, 'Font size/height exceeds safe limit (1024) for property ' + string(PropPath));
                    Exit(LAZ_ERR_INVALID);
                  end;
                  if (PrevObj is TCustomLabel) or ((PrevObj = nil) and (TObject(Obj) is TCustomLabel)) then
                  begin
                    if PrevObj = nil then PrevObj := TObject(Obj);
                    NewFontSize := TFont(Target).Size;
                    NewFontHeight := TFont(Target).Height;
                    if SameText(string(Info^.Name), 'Size') then
                    begin
                      NewFontSize := LongInt(Value);
                      NewFontHeight := 0;
                    end
                    else
                    begin
                      NewFontHeight := LongInt(Value);
                      NewFontSize := 0;
                    end;
                    if not LazCheckLabelAutoSize(TCustomLabel(PrevObj), TCustomLabel(PrevObj).Caption,
                      NewFontSize, NewFontHeight, TCustomLabel(PrevObj).AutoSize,
                      TCustomLabelAccess(PrevObj).WordWrap, ErrMsg) then
                    begin
                      LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                      Exit(LAZ_ERR_INVALID);
                    end;
                  end;
                end;
              end;
            tkSet:
              if (Value < 0) or (Value > High(LongWord)) then
              begin
                LazSetError(LAZ_ERR_INVALID, 'Set bitmask out of range for property ' + string(PropPath));
                Exit(LAZ_ERR_INVALID);
              end;
            tkBool:
              begin
                if Value <> 0 then Value := 1;
                if Target is TCustomLabel then
                begin
                  if (Value = 1) and SameText(string(Info^.Name), 'AutoSize') and
                     (not LazCheckLabelAutoSize(TCustomLabel(Target), TCustomLabel(Target).Caption,
                       TCustomLabel(Target).Font.Size, TCustomLabel(Target).Font.Height,
                       True, TCustomLabelAccess(Target).WordWrap, ErrMsg)) then
                  begin
                    LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                    Exit(LAZ_ERR_INVALID);
                  end
                  else if (Value = 0) and SameText(string(Info^.Name), 'WordWrap') and
                     (not LazCheckLabelAutoSize(TCustomLabel(Target), TCustomLabel(Target).Caption,
                       TCustomLabel(Target).Font.Size, TCustomLabel(Target).Font.Height,
                       TCustomLabel(Target).AutoSize, False, ErrMsg)) then
                  begin
                    LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
                    Exit(LAZ_ERR_INVALID);
                  end;
                end;
              end;
          end;
          {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
          // LAB-12: Work around upstream Lazarus Qt5/Qt6 QHeaderView::sectionSize NULL deref
          // when switching TCustomListView.ViewStyle on an allocated handle with columns.
          if (Info^.PropType^.Kind = tkEnumeration) and (Target is TCustomListView) and
             SameText(string(Info^.Name), 'ViewStyle') and TWinControl(Target).HandleAllocated then
          begin
            if GetOrdProp(Target, Info) <> Value then
            begin
              TCustomListViewAccess(Target).DestroyHandle;
              try
                SetOrdProp(Target, Info, Value);
              finally
                TWinControl(Target).HandleNeeded;
              end;
            end;
          end
          else
          {$ENDIF}
            SetOrdProp(Target, Info, Value);
        end;
      tkInt64, tkQWord:
        SetInt64Prop(Target, Info, Value);
    else
      LazSetError(LAZ_ERR_TYPE, 'Property is not ordinal: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_prop_get_float(Obj: TLazHandle; PropPath: PChar; OutVal: PDouble): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
begin
  LazClearError;
  if OutVal <> nil then
    OutVal^ := 0.0;
  if (Obj = nil) or (PropPath = nil) or (OutVal = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_get_float: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    if Info^.PropType^.Kind <> tkFloat then
    begin
      LazSetError(LAZ_ERR_TYPE, 'Property is not float: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    OutVal^ := GetFloatProp(Target, Info);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_prop_set_float(Obj: TLazHandle; PropPath: PChar; Value: Double): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
begin
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_set_float: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    if Info^.PropType^.Kind <> tkFloat then
    begin
      LazSetError(LAZ_ERR_TYPE, 'Property is not float: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    {$IFDEF LCLGTK3}{$IFDEF LAZ_FEAT_EXT}
    {$IF lcl_major < 5}
    // Workaround for Lazarus 4.x GTK3 TGtk3SpinEdit.CreateWidget casting
    // TCustomFloatSpinEdit to TCustomSpinEdit (Round(Increment) = 0 -> GTK3 segfault).
    if {$IFDEF LAZ_STATIC_LIB}LazInheritsByName(Target.ClassType, 'TCustomFloatSpinEdit')
       {$ELSE}(Target is TCustomFloatSpinEdit){$ENDIF} and
       SameText(string(Info^.Name), 'Increment') and (Abs(Value) < 1.0) then
      Value := 1.0;
    {$ENDIF}
    {$ENDIF}{$ENDIF}
    SetFloatProp(Target, Info, Value);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_prop_get_str(Obj: TLazHandle; PropPath: PChar): PChar; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  WR: TRect;
  {$IFDEF LINUX}
  Scale: Double;
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  QtW: TQtWidget;
  {$ENDIF}
  {$IFDEF LCLQT5}
  {$IF lcl_major < 3}
  EnvScaleStr: string;
  EnvScaleVal: Double;
  EnvScaleCode: Integer;
  {$ENDIF}
  {$ENDIF}
  {$ENDIF}
begin
  Result := PChar('');
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_get_str: null argument');
    Exit;
  end;
  if string(PropPath) = '__laz_window_rect' then
  begin
    try
      if (TObject(Obj) is TWinControl) and TWinControl(Obj).HandleAllocated and
         (LCLIntf.GetWindowRect(TWinControl(Obj).Handle, WR) <> 0) then
      begin
        {$IFDEF LINUX}
        // LAB-13: On Linux X11 HiDPI (QT_SCALE_FACTOR / GDK_SCALE), LCL GetWindowRect returns
        // logical coordinates while root-window capture tools (import/scrot) crop physical pixels.
        // Query fractional devicePixelRatioF on Qt6 / Qt5 (Lazarus >= 3), with QT_SCALE_FACTOR +
        // integer devicePixelRatio fallback on Lazarus 2.2 Qt5, and gtk_widget_get_scale_factor on GTK3.
        Scale := TWinControl(Obj).GetCanvasScaleFactor;
        {$IF DEFINED(LCLQT6)}
        QtW := TQtWidget(TWinControl(Obj).Handle);
        if (QtW <> nil) and (QtW.Widget <> nil) then
          Scale := QPaintDevice_devicePixelRatioF(QWidget_to_QPaintDevice(QtW.Widget));
        {$ELSEIF DEFINED(LCLQT5)}
        QtW := TQtWidget(TWinControl(Obj).Handle);
        if (QtW <> nil) and (QtW.Widget <> nil) then
        begin
          {$IF lcl_major >= 3}
          Scale := QPaintDevice_devicePixelRatioF(QWidget_to_QPaintDevice(QtW.Widget));
          {$ELSE}
          Scale := QPaintDevice_devicePixelRatio(QWidget_to_QPaintDevice(QtW.Widget));
          EnvScaleStr := Trim(GetEnvironmentVariable('QT_SCALE_FACTOR'));
          if EnvScaleStr <> '' then
          begin
            Val(EnvScaleStr, EnvScaleVal, EnvScaleCode);
            if (EnvScaleCode = 0) and (EnvScaleVal > 0.5) and (EnvScaleVal <= 8.0) then
              Scale := EnvScaleVal;
          end;
          {$ENDIF}
        end;
        {$ELSEIF DEFINED(LCLGTK3)}
        if (TWinControl(Obj).Handle <> 0) and (TGtk3Widget(TWinControl(Obj).Handle).Widget <> nil) then
          Scale := gtk_widget_get_scale_factor(TGtk3Widget(TWinControl(Obj).Handle).Widget);
        {$ENDIF}
        if Scale > 1.001 then
          Result := LazRetStr(Format('%d,%d,%d,%d', [
            Round(WR.Left * Scale),
            Round(WR.Top * Scale),
            Round((WR.Right - WR.Left) * Scale),
            Round((WR.Bottom - WR.Top) * Scale)
          ]))
        else
        {$ENDIF}
          Result := LazRetStr(Format('%d,%d,%d,%d', [WR.Left, WR.Top, WR.Right - WR.Left, WR.Bottom - WR.Top]));
      end;
    except
    end;
    Exit;
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit;
    end;
    case Info^.PropType^.Kind of
      tkSString, tkLString, tkAString:
        Result := LazRetStr(GetStrProp(Target, Info));
      tkWString:
        Result := LazRetStr(UTF8Encode(GetWideStrProp(Target, Info)));
      tkUString:
        Result := LazRetStr(UTF8Encode(GetUnicodeStrProp(Target, Info)));
      tkEnumeration:
        Result := LazRetStr(GetEnumProp(Target, Info));
      tkSet:
        Result := LazRetStr(GetSetProp(Target, Info, True));
      tkInteger, tkBool, tkChar:
        Result := LazRetStr(IntToStr(GetOrdProp(Target, Info)));
      tkWChar:
        Result := LazRetStr(UTF8Encode(WideString(WideChar(GetOrdProp(Target, Info)))));
      tkInt64:
        Result := LazRetStr(IntToStr(GetInt64Prop(Target, Info)));
      tkQWord:
        Result := LazRetStr(UIntToStr(QWord(GetInt64Prop(Target, Info))));
      tkFloat:
        Result := LazRetStr(FloatToStr(GetFloatProp(Target, Info)));
    else
      LazSetError(LAZ_ERR_TYPE, 'Property cannot be read as string: ' + string(PropPath));
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

const
  LAZ_MAX_FORM_CAPTION_BYTES = 4096;

function LazIsValidUTF8(const S: string): Boolean;
var
  I, Len: SizeInt;
  B0, B1, B2, B3: Byte;
begin
  Len := Length(S);
  I := 1;
  while I <= Len do
  begin
    B0 := Ord(S[I]);
    if B0 < $80 then
      Inc(I)
    else if (B0 >= $C2) and (B0 <= $DF) then
    begin
      if Len - I < 1 then Exit(False);
      B1 := Ord(S[I + 1]);
      if (B1 < $80) or (B1 > $BF) then Exit(False);
      Inc(I, 2);
    end
    else if (B0 >= $E0) and (B0 <= $EF) then
    begin
      if Len - I < 2 then Exit(False);
      B1 := Ord(S[I + 1]);
      B2 := Ord(S[I + 2]);
      if (B2 < $80) or (B2 > $BF) then Exit(False);
      if (B0 = $E0) and ((B1 < $A0) or (B1 > $BF)) then Exit(False)
      else if (B0 = $ED) and ((B1 < $80) or (B1 > $9F)) then Exit(False)
      else if (B1 < $80) or (B1 > $BF) then Exit(False);
      Inc(I, 3);
    end
    else if (B0 >= $F0) and (B0 <= $F4) then
    begin
      if Len - I < 3 then Exit(False);
      B1 := Ord(S[I + 1]);
      B2 := Ord(S[I + 2]);
      B3 := Ord(S[I + 3]);
      if (B2 < $80) or (B2 > $BF) or (B3 < $80) or (B3 > $BF) then Exit(False);
      if (B0 = $F0) and ((B1 < $90) or (B1 > $BF)) then Exit(False)
      else if (B0 = $F4) and ((B1 < $80) or (B1 > $8F)) then Exit(False)
      else if (B1 < $80) or (B1 > $BF) then Exit(False);
      Inc(I, 4);
    end
    else
      Exit(False);
  end;
  Result := True;
end;

function LazCheckControlStringProp(Target: TObject; Info: PPropInfo;
  const S, PropPath: string; out ErrMsg: string): Boolean;
var
  PropName: string;
begin
  Result := True;
  ErrMsg := '';
  PropName := string(Info^.Name);
  if (Target is TControl) and
     (SameText(PropName, 'Caption') or
      SameText(PropName, 'Text') or
      SameText(PropName, 'Hint')) then
  begin
    if not LazIsValidUTF8(S) then
    begin
      ErrMsg := 'Invalid UTF-8 string for property ' + PropPath;
      Exit(False);
    end;
    if (Target is TCustomForm) and SameText(PropName, 'Caption') and
       (Length(S) > LAZ_MAX_FORM_CAPTION_BYTES) then
    begin
      ErrMsg := 'Form Caption exceeds maximum length (' +
                IntToStr(LAZ_MAX_FORM_CAPTION_BYTES) + ' bytes) for property ' + PropPath;
      Exit(False);
    end;
  end;
end;

function laz_prop_set_str(Obj: TLazHandle; PropPath: PChar; Value: PChar): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  S, ErrMsg: string;
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  WS: WideString;
  I: Integer;
  NewEnumVal: LongInt;
  WantQtDark: Integer;
  {$ENDIF}
  {$IFDEF LCLGTK3}
  DarkVal: TGValue;
  {$ENDIF}
begin
  LazClearError;
  if (Obj = nil) and (PropPath <> nil) and (string(PropPath) = '__laz_teardown') then
  begin
    LazCancelPendingSyncTasks(True);
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    // Tear down Qt5/Qt6 Application/Screen/WidgetSet before main() returns to exit(),
    // while QtCore/QtGui/QtDBus statics and TLS are still alive (glibc runs __run_exit_handlers before _dl_fini).
    try
      if GOrigQtPalette <> nil then
      begin
        QPalette_Destroy(GOrigQtPalette);
        GOrigQtPalette := nil;
      end;
      GQtDarkThemeState := -1;
      {$IF DEFINED(LAZ_STATIC_LIB)}
      if Assigned(GLazStaticPreWidgetSetFini) then
        GLazStaticPreWidgetSetFini();
      {$ELSEIF DEFINED(LAZ_FEAT_TACHART)}
      // In full/TAChart builds, IDEWindowIntf's finalization frees IDEDialogLayoutList,
      // whose destructor calls Screen.RemoveHandlerRemoveForm without checking Screen <> nil.
      // Free these globals while Screen is still alive before tearing down Screen.
      if Screen <> nil then
      begin
        FreeAndNil(IDEWindowCreators);
        FreeAndNil(IDEDialogLayoutList);
      end;
      {$ENDIF}
      if WidgetSet <> nil then
        Forms.FreeWidgetSet;
      if Screen <> nil then
      begin
        Screen.Free;
        Screen := nil;
      end;
    except
    end;
    {$ENDIF}
    {$IFDEF LCLGTK3}
    try
      if GGtk3DarkProvider <> nil then
      begin
        if gdk_screen_get_default() <> nil then
          gtk_style_context_remove_provider_for_screen(
            gdk_screen_get_default(), PGtkStyleProvider(GGtk3DarkProvider));
        g_object_unref(GGtk3DarkProvider);
        GGtk3DarkProvider := nil;
      end;
      if GGtk3CompactProvider <> nil then
      begin
        if gdk_screen_get_default() <> nil then
          gtk_style_context_remove_provider_for_screen(
            gdk_screen_get_default(), PGtkStyleProvider(GGtk3CompactProvider));
        g_object_unref(GGtk3CompactProvider);
        GGtk3CompactProvider := nil;
      end;
    except
    end;
    {$ENDIF}
    Exit(LAZ_OK);
  end;
  if (Obj = nil) and (PropPath <> nil) and (string(PropPath) = '__laz_dark_theme') then
  begin
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    try
      if QCoreApplication_instance() <> nil then
      begin
        if (Value <> nil) and (string(Value) = '1') then
          WantQtDark := 1
        else
          WantQtDark := 0;
        // Skip redundant palette/QStyleSheetStyle teardowns on repeated calls
        // (avoids Qt 5.15 QFusionStyle::polish/QMetaObject::cast churn after deleteLater).
        if WantQtDark = GQtDarkThemeState then
          Exit(LAZ_OK);
        if WantQtDark = 1 then
        begin
          GQtDarkThemeState := 1;
          ApplyQtDarkPalette(True);
          S :=
            'QWidget { background-color: #1E2026; color: #E4E7EE; }' +
            'QMainWindow, QDialog { background-color: #1E2026; color: #E4E7EE; }' +
            'QMenuBar { background-color: #1E2026; color: #E4E7EE; border-bottom: 1px solid #3A3F4C; }' +
            'QMenuBar::item { background: transparent; padding: 4px 10px; }' +
            'QMenuBar::item:selected { background-color: #343844; }' +
            'QMenu { background-color: #262931; color: #E4E7EE; border: 1px solid #3A3F4C; }' +
            'QMenu::item:selected { background-color: #2D5C9C; }' +
            'QToolBar { background-color: #1E2026; border: none; border-bottom: 1px solid #3A3F4C; spacing: 4px; }' +
            'QToolButton { background-color: transparent; color: #E4E7EE; border: 1px solid transparent; border-radius: 4px; padding: 4px 8px; }' +
            'QToolButton:hover { background-color: #343844; border-color: #3A3F4C; }' +
            'QToolButton:pressed { background-color: #404654; }' +
            'QTabWidget::pane { background-color: #262931; border: 1px solid #3A3F4C; top: -1px; }' +
            'QTabBar::tab { background-color: #1E2026; color: #9EA5B4; border: 1px solid transparent; border-right: 1px solid #3A3F4C; padding: 6px 14px; }' +
            'QTabBar::tab:selected { background-color: #262931; color: #E4E7EE; border-top: 2px solid #4C9AFF; border-left: 1px solid #3A3F4C; border-right: 1px solid #3A3F4C; }' +
            'QTabBar::tab:hover:!selected { background-color: #343844; color: #E4E7EE; }' +
            'QStatusBar { background-color: #1E2026; color: #9EA5B4; border-top: 1px solid #3A3F4C; }' +
            'QStatusBar::item { border: none; }' +
            'QPushButton { background-color: #2C303A; color: #E4E7EE; border: 1px solid #3A3F4C; border-radius: 4px; padding: 4px 12px; }' +
            'QPushButton:hover { background-color: #343844; border-color: #4C9AFF; }' +
            'QPushButton:pressed { background-color: #404654; }' +
            'QLineEdit, QPlainTextEdit, QTextEdit, QSpinBox, QDoubleSpinBox, QComboBox, QAbstractItemView { background-color: #181A20; color: #E4E7EE; border: 1px solid #3A3F4C; selection-background-color: #2D5C9C; selection-color: #FFFFFF; }' +
            'QHeaderView::section { background-color: #262931; color: #E4E7EE; border: none; border-right: 1px solid #3A3F4C; border-bottom: 1px solid #3A3F4C; padding: 4px 8px; }' +
            'QGroupBox { color: #E4E7EE; }' +
            'QProgressBar { background-color: #262931; border: 1px solid #3A3F4C; border-radius: 4px; text-align: center; color: #E4E7EE; }' +
            'QProgressBar::chunk { background-color: #4C9AFF; border-radius: 3px; }' +
            'QScrollBar:vertical { background: #181A20; width: 12px; margin: 0; }' +
            'QScrollBar::handle:vertical { background: #3A3F4C; min-height: 24px; border-radius: 4px; margin: 2px; }' +
            'QScrollBar::handle:vertical:hover { background: #505768; }' +
            'QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical { height: 0; }' +
            'QScrollBar:horizontal { background: #181A20; height: 12px; margin: 0; }' +
            'QScrollBar::handle:horizontal { background: #3A3F4C; min-width: 24px; border-radius: 4px; margin: 2px; }' +
            'QScrollBar::handle:horizontal:hover { background: #505768; }' +
            'QScrollBar::add-line:horizontal, QScrollBar::sub-line:horizontal { width: 0; }' +
            'QScrollBar::corner { background: #181A20; }';
          WS := WideString(S);
          QApplication_setStyleSheet(QApplicationH(QCoreApplication_instance()), @WS);
        end
        else
        begin
          GQtDarkThemeState := 0;
          WS := '';
          if (Application = nil) or (Application.ModalLevel = 0) then
            QCoreApplication_sendPostedEvents(nil, Integer(QEventDeferredDelete));
          QApplication_setStyleSheet(QApplicationH(QCoreApplication_instance()), @WS);
          ApplyQtDarkPalette(False);
          if (GOrigQtPalette <> nil) and (Screen <> nil) then
            for I := 0 to Screen.FormCount - 1 do
              ResetQtChildPalettes(Screen.Forms[I], GOrigQtPalette);
        end;
      end;
    except
    end;
    {$ENDIF}
    {$IFDEF LCLGTK2}
    try
      LazGtk2ApplyDarkRc((Value <> nil) and (string(Value) = '1'));
    except
    end;
    {$ENDIF}
    {$IFDEF LCLGTK3}
    try
      if gtk_settings_get_default <> nil then
      begin
        DarkVal.clear;
        DarkVal.init(5 shl G_TYPE_FUNDAMENTAL_SHIFT); // G_TYPE_BOOLEAN
        DarkVal.set_boolean((Value <> nil) and (string(Value) = '1'));
        g_object_set_property(gtk_settings_get_default, 'gtk-application-prefer-dark-theme', @DarkVal);
        DarkVal.unset;
      end;
      if gdk_screen_get_default <> nil then
      begin
        if GGtk3DarkProvider = nil then
        begin
          GGtk3DarkProvider := gtk_css_provider_new();
          gtk_style_context_add_provider_for_screen(
            gdk_screen_get_default(), PGtkStyleProvider(GGtk3DarkProvider), 800);
        end;
        if (Value <> nil) and (string(Value) = '1') then
          S :=
            'window, dialog, .background { background-color: #1E2026; color: #E4E7EE; }' + LineEnding +
            'menubar { background-color: #1E2026; color: #E4E7EE; border-bottom: 1px solid #3A3F4C; }' + LineEnding +
            'menubar > menuitem:hover { background-color: #343844; color: #FFFFFF; }' + LineEnding +
            'menu { background-color: #262931; color: #E4E7EE; border: 1px solid #3A3F4C; }' + LineEnding +
            'menu > menuitem:hover { background-color: #2D5C9C; color: #FFFFFF; }' + LineEnding +
            'toolbar { background-image: none; background-color: #1E2026; color: #E4E7EE; border-bottom: 1px solid #3A3F4C; }' + LineEnding +
            'statusbar { background-color: #1E2026; color: #9EA5B4; border-top: 1px solid #3A3F4C; }' + LineEnding +
            'button { background-image: none; background-color: #2C303A; color: #E4E7EE; border: 1px solid #3A3F4C; box-shadow: none; text-shadow: none; }' + LineEnding +
            'button:hover { background-color: #343844; border-color: #4C9AFF; }' + LineEnding +
            'button:active, button:checked { background-color: #404654; }' + LineEnding +
            'button:disabled { background-color: #23262E; color: #7A8294; border-color: #2F333E; }' + LineEnding +
            'entry, spinbutton, combobox button, textview, textview text, treeview.view { background-image: none; background-color: #181A20; color: #E4E7EE; border-color: #3A3F4C; caret-color: #E4E7EE; }' + LineEnding +
            'entry selection, textview text selection, treeview.view:selected { background-color: #2D5C9C; color: #FFFFFF; }' + LineEnding +
            'notebook > header { background-color: #1E2026; border-color: #3A3F4C; }' + LineEnding +
            'notebook > header tab { background-color: #1E2026; color: #9EA5B4; }' + LineEnding +
            'notebook > header tab:checked { background-color: #262931; color: #E4E7EE; box-shadow: inset 0 -2px #4C9AFF; }' + LineEnding +
            'notebook > stack { background-color: #262931; color: #E4E7EE; }' + LineEnding +
            'treeview header button { background-image: none; background-color: #262931; color: #E4E7EE; border-color: #3A3F4C; }' + LineEnding +
            'frame > border { border-color: #3A3F4C; }' + LineEnding +
            'separator { background-color: #3A3F4C; }' + LineEnding +
            'checkbutton check, radiobutton radio { background-image: none; background-color: #181A20; border-color: #4A5060; }' + LineEnding +
            'checkbutton check:checked, radiobutton radio:checked { background-color: #2D5C9C; border-color: #4C9AFF; color: #FFFFFF; }' + LineEnding +
            'progressbar trough { background-color: #262931; border-color: #3A3F4C; }' + LineEnding +
            'progressbar progress { background-color: #4C9AFF; border-color: #4C9AFF; }' + LineEnding +
            'scrollbar slider { background-color: #3A3F4C; }' + LineEnding +
            'scrollbar trough { background-color: #181A20; }'
        else
          S := '';
        gtk_css_provider_load_from_data(GGtk3DarkProvider, PAnsiChar(S), Length(S), nil);
      end;
    except
    end;
    {$ENDIF}
    {$IFDEF LCLCocoa}
    try
      if (NSApp <> nil) and NSApplication(NSApp).respondsToSelector(ObjCSelector('setAppearance:')) then
      begin
        if (Value <> nil) and (string(Value) = '1') then
          NSApplication(NSApp).setAppearance(NSAppearance.appearanceNamed(NSSTR('NSAppearanceNameDarkAqua')))
        else
          NSApplication(NSApp).setAppearance(nil);
      end;
    except
    end;
    {$ENDIF}
    Exit(LAZ_OK);
  end;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_set_str: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  if Value <> nil then
    S := string(Value)
  else
    S := '';
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    case Info^.PropType^.Kind of
      tkSString, tkLString, tkAString:
        begin
          if not LazCheckControlStringProp(Target, Info, S, string(PropPath), ErrMsg) then
          begin
            LazSetError(LAZ_ERR_INVALID, ErrMsg);
            Exit(LAZ_ERR_INVALID);
          end;
          if (Target is TCustomLabel) and SameText(string(Info^.Name), 'Caption') then
          begin
            if not LazCheckLabelAutoSize(TCustomLabel(Target), S,
              TCustomLabel(Target).Font.Size, TCustomLabel(Target).Font.Height,
              TCustomLabel(Target).AutoSize, TCustomLabelAccess(Target).WordWrap, ErrMsg) then
            begin
              LazSetError(LAZ_ERR_INVALID, ErrMsg + ' for property ' + string(PropPath));
              Exit(LAZ_ERR_INVALID);
            end;
          end;
          SetStrProp(Target, Info, S);
        end;
      tkWString:
        begin
          if not LazCheckControlStringProp(Target, Info, S, string(PropPath), ErrMsg) then
          begin
            LazSetError(LAZ_ERR_INVALID, ErrMsg);
            Exit(LAZ_ERR_INVALID);
          end;
          SetWideStrProp(Target, Info, UTF8Decode(S));
        end;
      tkUString:
        begin
          if not LazCheckControlStringProp(Target, Info, S, string(PropPath), ErrMsg) then
          begin
            LazSetError(LAZ_ERR_INVALID, ErrMsg);
            Exit(LAZ_ERR_INVALID);
          end;
          SetUnicodeStrProp(Target, Info, UTF8Decode(S));
        end;
      tkEnumeration:
        begin
          {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
          // LAB-12: Work around upstream Lazarus Qt5/Qt6 QHeaderView::sectionSize NULL deref
          // when switching TCustomListView.ViewStyle on an allocated handle with columns.
          if (Target is TCustomListView) and SameText(string(Info^.Name), 'ViewStyle') and
             TWinControl(Target).HandleAllocated then
          begin
            NewEnumVal := GetEnumValue(Info^.PropType, S);
            if NewEnumVal < 0 then
              SetEnumProp(Target, Info, S) // raises standard invalid enum exception without destroying handle
            else if GetOrdProp(Target, Info) <> NewEnumVal then
            begin
              TCustomListViewAccess(Target).DestroyHandle;
              try
                SetOrdProp(Target, Info, NewEnumVal);
              finally
                TWinControl(Target).HandleNeeded;
              end;
            end;
          end
          else
          {$ENDIF}
            SetEnumProp(Target, Info, S);
        end;
      tkSet:
        SetSetProp(Target, Info, S);
      tkChar:
        if Length(S) > 0 then
          SetOrdProp(Target, Info, Ord(S[1]))
        else
          SetOrdProp(Target, Info, 0);
      tkWChar:
        if Length(S) > 0 then
          SetOrdProp(Target, Info, Ord(UTF8Decode(S)[1]))
        else
          SetOrdProp(Target, Info, 0);
    else
      LazSetError(LAZ_ERR_TYPE, 'Property cannot be written as string: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_prop_get_obj(Obj: TLazHandle; PropPath: PChar): TLazHandle; LAZ_CALL;
var
  Target, Cnv: TObject;
  Info: PPropInfo;
begin
  Result := nil;
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_get_obj: null argument');
    Exit;
  end;
  try
    if SameText(string(PropPath), 'Canvas') then
    begin
      Cnv := TryGetPublicCanvas(TObject(Obj));
      if Cnv <> nil then
        Exit(Cnv);
    end;
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit;
    end;
    if Info^.PropType^.Kind <> tkClass then
    begin
      LazSetError(LAZ_ERR_TYPE, 'Property is not object: ' + string(PropPath));
      Exit;
    end;
    Result := GetObjectProp(Target, Info);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_prop_set_obj(Obj: TLazHandle; PropPath: PChar; Value: TLazHandle): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  ExpectedCls: TClass;
  TD: PTypeData;
begin
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_set_obj: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    if Info^.PropType^.Kind <> tkClass then
    begin
      LazSetError(LAZ_ERR_TYPE, 'Property is not object: ' + string(PropPath));
      Exit(LAZ_ERR_TYPE);
    end;
    if Value <> nil then
    begin
      TD := GetTypeData(Info^.PropType);
      if TD <> nil then
        ExpectedCls := TD^.ClassType
      else
        ExpectedCls := nil;
      if (ExpectedCls <> nil) and (not (TObject(Value) is ExpectedCls)) then
      begin
        LazSetError(LAZ_ERR_TYPE, 'Incompatible object class ' + TObject(Value).ClassName +
          ' for property ' + string(PropPath) + ' (expected ' + ExpectedCls.ClassName + ')');
        Exit(LAZ_ERR_TYPE);
      end;
    end;
    SetObjectProp(Target, Info, TObject(Value));
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

{$IFDEF LCLGTK2}
finalization
  if (GGtk2DarkRcFile <> '') and FileExists(GGtk2DarkRcFile) then
    DeleteFile(GGtk2DarkRcFile);
{$ENDIF}

end.
