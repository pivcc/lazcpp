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
  Controls, Forms, ExtCtrls, InterfaceBase, LCLIntf
  {$IFDEF LCLQT5}, qt5{$ENDIF}
  {$IFDEF LCLQT6}, qt6{$ENDIF}
  {$IFDEF LCLGTK2}, Gtk2{$ENDIF}
  {$IFDEF LCLCocoa}, CocoaAll, cocoa_extra{$ENDIF}
  {$IFDEF LCLGTK3}, LCLVersion, LazGtk3, LazGdk3, LazGObject2{$IFDEF LAZ_FEAT_EXT}, Spin{$ENDIF}{$ENDIF};

type
  TGraphicControlAccess = class(TGraphicControl);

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
    QCoreApplication_sendPostedEvents(nil, 0);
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

function ResolvePropPath(Root: TObject; const Path: string;
  out Target: TObject; out PropInfo: PPropInfo): Boolean;
var
  Cur, NextObj: TObject;
  Rem, Seg: string;
  DotPos: SizeInt;
  Info: PPropInfo;
begin
  Result := False;
  Target := nil;
  PropInfo := nil;
  if (Root = nil) or (Path = '') then
    Exit;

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
      Cur := NextObj;
      Continue;
    end;
    Info := GetPropInfo(Cur, Seg);
    if (Info = nil) or (Info^.PropType^.Kind <> tkClass) then
      Exit;
    Cur := GetObjectProp(Cur, Info);
    if Cur = nil then
      Exit;
  end;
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

function laz_prop_set_int(Obj: TLazHandle; PropPath: PChar; Value: Int64): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
begin
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_set_int: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    if not ResolvePropPath(TObject(Obj), string(PropPath), Target, Info) then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Property not found: ' + string(PropPath));
      Exit(LAZ_ERR_NOT_FOUND);
    end;
    case Info^.PropType^.Kind of
      tkInteger, tkChar, tkEnumeration, tkSet, tkWChar, tkBool:
        SetOrdProp(Target, Info, PtrInt(Value));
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
    if (Target is TCustomFloatSpinEdit) and SameText(string(Info^.Name), 'Increment') and
       (Abs(Value) < 1.0) then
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
        Result := LazRetStr(Format('%d,%d,%d,%d', [WR.Left, WR.Top, WR.Right - WR.Left, WR.Bottom - WR.Top]));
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

function laz_prop_set_str(Obj: TLazHandle; PropPath: PChar; Value: PChar): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  S: string;
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  WS: WideString;
  {$ENDIF}
  {$IFDEF LCLGTK3}
  DarkVal: TGValue;
  {$ENDIF}
begin
  LazClearError;
  if (Obj = nil) and (PropPath <> nil) and (string(PropPath) = '__laz_teardown') then
  begin
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    // Tear down Qt5/Qt6 Application/Screen/WidgetSet before main() returns to exit(),
    // while QtCore/QtGui/QtDBus statics and TLS are still alive (glibc runs __run_exit_handlers before _dl_fini).
    try
      if GOrigQtPalette <> nil then
      begin
        QPalette_Destroy(GOrigQtPalette);
        GOrigQtPalette := nil;
      end;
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
        ApplyQtDarkPalette((Value <> nil) and (string(Value) = '1'));
        if (Value <> nil) and (string(Value) = '1') then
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
            'QGroupBox { border: 1px solid #3A3F4C; border-radius: 4px; margin-top: 10px; padding-top: 8px; color: #E4E7EE; }' +
            'QGroupBox::title { subcontrol-origin: margin; left: 10px; padding: 0 4px; color: #E4E7EE; }' +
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
            'QScrollBar::corner { background: #181A20; }'
        else
          S := '';
        WS := WideString(S);
        QApplication_setStyleSheet(QApplicationH(QCoreApplication_instance()), @WS);
      end;
    except
    end;
    {$ENDIF}
    {$IFDEF LCLGTK2}
    try
      if (Value <> nil) and (string(Value) = '1') then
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
          'class "GtkNotebook" style : highest "lazcpp_dark_tab"' + LineEnding
      else
        S :=
          'style "lazcpp_light" {' + LineEnding +
          '  bg[NORMAL]      = "#EDEDED"' + LineEnding +
          '  bg[PRELIGHT]    = "#F5F5F5"' + LineEnding +
          '  bg[ACTIVE]      = "#DCDCDC"' + LineEnding +
          '  bg[SELECTED]    = "#4A90D9"' + LineEnding +
          '  bg[INSENSITIVE] = "#EDEDED"' + LineEnding +
          '  base[NORMAL]    = "#FFFFFF"' + LineEnding +
          '  base[ACTIVE]    = "#DCDCDC"' + LineEnding +
          '  base[SELECTED]  = "#4A90D9"' + LineEnding +
          '  base[INSENSITIVE] = "#EDEDED"' + LineEnding +
          '  fg[NORMAL]      = "#1F1F1F"' + LineEnding +
          '  fg[PRELIGHT]    = "#000000"' + LineEnding +
          '  fg[ACTIVE]      = "#1F1F1F"' + LineEnding +
          '  fg[SELECTED]    = "#FFFFFF"' + LineEnding +
          '  fg[INSENSITIVE] = "#8C8C8C"' + LineEnding +
          '  text[NORMAL]    = "#1F1F1F"' + LineEnding +
          '  text[PRELIGHT]  = "#000000"' + LineEnding +
          '  text[ACTIVE]    = "#1F1F1F"' + LineEnding +
          '  text[SELECTED]  = "#FFFFFF"' + LineEnding +
          '  text[INSENSITIVE] = "#8C8C8C"' + LineEnding +
          '}' + LineEnding +
          'class "GtkWidget" style : highest "lazcpp_light"' + LineEnding +
          'class "GtkScrollbar" style : highest "lazcpp_light"' + LineEnding +
          'class "GtkNotebook" style : highest "lazcpp_light"' + LineEnding;
      gtk_rc_parse_string(PAnsiChar(S));
      gtk_rc_reset_styles(gtk_settings_get_default());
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
        SetStrProp(Target, Info, S);
      tkWString:
        SetWideStrProp(Target, Info, UTF8Decode(S));
      tkUString:
        SetUnicodeStrProp(Target, Info, UTF8Decode(S));
      tkEnumeration:
        SetEnumProp(Target, Info, S);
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

end.
