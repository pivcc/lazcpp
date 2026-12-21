unit laz_lfm;

{$mode objfpc}{$H+}
{$I laz_abi.inc}
{$IFDEF LAZ_USE_GENERATED_FEATURES}{$I laz_active_features.inc}{$ELSE}{$I laz_features.inc}{$ENDIF}

interface

uses
  Classes, SysUtils, TypInfo, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Menus,
  LResources, laz_types
  {$IFDEF LAZ_FEAT_EXT}, Buttons, Spin, CheckLst, MaskEdit, ColorBox, EditBtn, ComboEx,
    ActnList, ButtonPanel, PairSplitter, Arrow, PopupNotifier{$ENDIF}
  {$IFDEF LAZ_FEAT_GRIDS}, Grids, ValEdit{$ENDIF}
  {$IFDEF LAZ_FEAT_DATETIME}, DateTimePicker, Calendar{$ENDIF}
  {$IFDEF LAZ_FEAT_DIALOGS}, Dialogs, ExtDlgs{$ENDIF}
  {$IFDEF LAZ_FEAT_SHELL}, ShellCtrls, FileCtrl{$ENDIF}
  {$IFDEF LAZ_FEAT_LAZCTRLS}, DividerBevel, ExtendedNotebook, ListFilterEdit,
    ListViewFilterEdit, TreeFilterEdit, CheckBoxThemed, ShortPathEdit{$ENDIF}
  {$IFDEF LAZ_FEAT_STORAGE}, IniPropStorage, XMLPropStorage, JSONPropStorage{$ENDIF}
  {$IFDEF LAZ_FEAT_PRINTERS}, PrintersDlgs{$ENDIF}
  {$IFDEF LAZ_FEAT_SYNEDIT}, SynEdit, SynHighlighterCpp, SynHighlighterPas,
    SynHighlighterHTML, SynHighlighterXML, SynHighlighterSQL, SynHighlighterIni,
    SynHighlighterPython{$ENDIF}
  {$IFDEF LAZ_FEAT_TACHART}, TAGraph, TASeries{$ENDIF}
  {$IFDEF LAZ_HAS_3RDPARTY}{$I laz_3rdparty_uses.inc}{$ENDIF};

function LazFindRegisteredClass(const AClassName: string): TComponentClass;

function laz_create(ClassName: PChar; Owner: TLazHandle): TLazHandle; LAZ_CALL;
function laz_create_control(ClassName: PChar; Owner, Parent: TLazHandle): TLazHandle; LAZ_CALL;
procedure laz_free(Obj: TLazHandle); LAZ_CALL;
function laz_load_lfm_file(FormObj: TLazHandle; FilePath: PChar): Int32; LAZ_CALL;
function laz_load_lfm_memory(FormObj: TLazHandle; Data: Pointer; DataLen: Int32): Int32; LAZ_CALL;
function laz_export_rtti_json: PChar; LAZ_CALL;

implementation

uses
  fgl{$IFDEF MSWINDOWS}, Windows, Win32Proc{$ENDIF}{$IFDEF LCLGTK3}, LCLVersion{$ENDIF};

type
  TClassMap = specialize TFPGMap<string, TComponentClass>;

  TLazFormReader = class
  public
    procedure HandleFindComponentClass(AReader: TReader; const AClassName: string;
      var AComponentClass: TComponentClass);
    procedure HandlePropertyNotFound(AReader: TReader; AInstance: TPersistent;
      var APropName: string; AIsPath: Boolean; var AHandled, ASkip: Boolean);
    procedure HandleFindMethod(AReader: TReader; const AMethodName: string;
      var Address: CodePointer; var Error: Boolean);
    procedure HandleError(AReader: TReader; const AMessage: string;
      var AHandled: Boolean);
    function ReadStreamIntoForm(AStream: TStream; ARoot: TComponent): Int32;
  end;

var
  GClassMap: TClassMap;

procedure RegClass(C: TComponentClass); inline;
begin
  if C <> nil then
    GClassMap.AddOrSetData(UpperCase(C.ClassName), C);
end;

procedure RegClasses(const Arr: array of TComponentClass);
var
  C: TComponentClass;
begin
  for C in Arr do
    RegClass(C);
end;

procedure RegisterBuiltInClasses;
begin
  GClassMap := TClassMap.Create;
  GClassMap.Sorted := True;

  {$IFDEF LAZ_CUSTOM_CLASS_FILTER}
    {$I laz_custom_register.inc}
  {$ELSE}
    // Feature: core (always enabled - 23 essential LCL classes)
    RegClasses([
      TForm, TFrame,
      TPanel, TGroupBox, TScrollBox, TSplitter, TPageControl, TTabSheet,
      TPaintBox, TImage,
      TButton, TLabel, TEdit, TMemo,
      TCheckBox, TRadioButton, TListBox, TComboBox,
      TMainMenu, TPopupMenu, TMenuItem, TStatusBar, TTimer
    ]);

    {$IFDEF LAZ_FEAT_EXT}
    // Feature: ext (47 extended standard LCL controls)
    RegClasses([
      TFlowPanel, THeaderControl, TBevel, TShape, TScrollBar,
      TButtonPanel, TPairSplitter, TPairSplitterSide, TNotebook, TPage,
      TControlBar, TTabControl, TArrow,
      TBitBtn, TSpeedButton, TColorButton, TToggleBox, TStaticText,
      TLabeledEdit, TMaskEdit, TSpinEdit, TFloatSpinEdit,
      TDirectoryEdit, TFileNameEdit, TDateEdit, TTimeEdit, TCalcEdit,
      TRadioGroup, TCheckGroup, TCheckListBox,
      TComboBoxEx, TCheckComboBox, TColorBox, TColorListBox,
      TToolBar, TToolButton, TCoolBar, TActionList, TAction,
      TProgressBar, TTrackBar, TUpDown, TImageList,
      TTrayIcon, TIdleTimer, TApplicationProperties, TPopupNotifier
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_GRIDS}
    // Feature: grids (5 data views: grids, tree, listview)
    RegClasses([
      TStringGrid, TDrawGrid, TValueListEditor, TTreeView, TListView
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_DATETIME}
    // Feature: datetime (2 date/calendar controls)
    RegClasses([
      TDateTimePicker, TCalendar
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_DIALOGS}
    // Feature: dialogs (12 standard & extended system dialogs)
    RegClasses([
      TOpenDialog, TSaveDialog, TSelectDirectoryDialog,
      TColorDialog, TFontDialog, TTaskDialog,
      TOpenPictureDialog, TSavePictureDialog,
      TFindDialog, TReplaceDialog, TCalculatorDialog, TCalendarDialog
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_SHELL}
    // Feature: shell (4 file/shell explorer controls)
    RegClasses([
      TShellTreeView, TShellListView, TFileListBox, TFilterComboBox
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_LAZCTRLS}
    // Feature: lazctrls (7 LazControls package controls)
    RegClasses([
      TDividerBevel, TExtendedNotebook,
      TListFilterEdit, TListViewFilterEdit, TTreeFilterEdit,
      TCheckBoxThemed, TShortPathEdit
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_STORAGE}
    // Feature: storage (3 form property storage components)
    RegClasses([
      TIniPropStorage, TXMLPropStorage, TJSONPropStorage
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_PRINTERS}
    // Feature: printers (3 printer dialogs)
    RegClasses([
      TPrintDialog, TPrinterSetupDialog, TPageSetupDialog
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_SYNEDIT}
    // Feature: synedit (8 code editor + syntax highlighters)
    RegClasses([
      TSynEdit, TSynCppSyn, TSynPasSyn, TSynHTMLSyn,
      TSynXMLSyn, TSynSQLSyn, TSynIniSyn, TSynPythonSyn
    ]);
    {$ENDIF}

    {$IFDEF LAZ_FEAT_TACHART}
    // Feature: tachart (5 scientific chart & series classes)
    RegClasses([
      TChart, TLineSeries, TBarSeries, TAreaSeries, TPieSeries
    ]);
    {$ENDIF}

    {$IFDEF LAZ_HAS_3RDPARTY}
    {$I laz_3rdparty_register.inc}
    {$ENDIF}
  {$ENDIF}
end;

function LazFindRegisteredClass(const AClassName: string): TComponentClass;
var
  Idx: Integer;
begin
  Result := nil;
  if GClassMap.Find(UpperCase(AClassName), Idx) then
    Result := GClassMap.Data[Idx];
end;

procedure TLazFormReader.HandleFindComponentClass(AReader: TReader;
  const AClassName: string; var AComponentClass: TComponentClass);
var
  Found: TComponentClass;
begin
  Found := LazFindRegisteredClass(AClassName);
  if Found <> nil then
    AComponentClass := Found;
end;

procedure TLazFormReader.HandlePropertyNotFound(AReader: TReader;
  AInstance: TPersistent; var APropName: string; AIsPath: Boolean;
  var AHandled, ASkip: Boolean);
begin
  ASkip := True;
end;

procedure TLazFormReader.HandleFindMethod(AReader: TReader;
  const AMethodName: string; var Address: CodePointer; var Error: Boolean);
begin
  // Ignore Lazarus IDE design-time event stubs; C++ binds events by component name.
  Address := nil;
  Error := False;
end;

procedure TLazFormReader.HandleError(AReader: TReader;
  const AMessage: string; var AHandled: Boolean);
begin
  // Do not silently swallow real class-not-found or property-type errors;
  // benign IDE design-time properties and event stubs are already handled
  // by HandlePropertyNotFound and HandleFindMethod.
  AHandled := False;
end;

function LazValidateLfmText(const AText: RawByteString; out AErrMsg: string): Boolean;
const
  MAX_DELIM_DEPTH = 256;
  MAX_OBJ_DEPTH = 512;
var
  Len, I, J, StartI, DelimDepth, ObjDepth, CollDepth: SizeInt;
  DelimStack: array[0..MAX_DELIM_DEPTH - 1] of Char;
  Ch, PrevNonWs, NextNonWs: Char;
  Ident: string;
  PrevKwIsObjDecl: Boolean;
begin
  Result := True;
  AErrMsg := '';
  Len := Length(AText);
  I := 1;
  DelimDepth := 0;
  ObjDepth := 0;
  CollDepth := 0;
  FillChar(DelimStack, SizeOf(DelimStack), 0);
  PrevNonWs := #0;
  PrevKwIsObjDecl := False;

  while I <= Len do
  begin
    Ch := AText[I];
    // FPC TParser treats raw NUL as EOF.
    if Ch = #0 then
      Break;

    if Ch in [#9, #10, #13, ' '] then
    begin
      Inc(I);
      Continue;
    end;

    // Single-quoted Pascal string literal ('...''...'), cannot span raw newlines.
    if Ch = '''' then
    begin
      PrevKwIsObjDecl := False;
      Inc(I);
      while I <= Len do
      begin
        if (AText[I] = #0) or (AText[I] = #10) or (AText[I] = #13) then
        begin
          AErrMsg := 'Unterminated string literal in LFM';
          Exit(False);
        end;
        if AText[I] = '''' then
        begin
          if (I < Len) and (AText[I + 1] = '''') then
            Inc(I, 2)
          else
          begin
            Inc(I);
            Break;
          end;
        end
        else
          Inc(I);
      end;
      PrevNonWs := '''';
      Continue;
    end;

    // Binary hex block { ... } consumed by TParser.HexToBinary.
    if Ch = '{' then
    begin
      PrevKwIsObjDecl := False;
      Inc(I);
      while (I <= Len) and (AText[I] <> '}') and (AText[I] <> #0) do
        Inc(I);
      if (I > Len) or (AText[I] <> '}') then
      begin
        AErrMsg := 'Unclosed binary hex block in LFM';
        Exit(False);
      end;
      Inc(I);
      PrevNonWs := '}';
      Continue;
    end;

    // Control-char literal (#123 or #$1F).
    if Ch = '#' then
    begin
      PrevKwIsObjDecl := False;
      Inc(I);
      if (I <= Len) and (AText[I] = '$') then
      begin
        Inc(I);
        while (I <= Len) and (AText[I] in ['0'..'9', 'a'..'f', 'A'..'F']) do
          Inc(I);
      end
      else
      begin
        while (I <= Len) and (AText[I] in ['0'..'9']) do
          Inc(I);
      end;
      PrevNonWs := '#';
      Continue;
    end;

    // Delimiter stack matching: prevents unbalanced/deep nesting & guards '(' ... 'end' loop.
    if Ch in ['(', '[', '<'] then
    begin
      PrevKwIsObjDecl := False;
      if DelimDepth >= MAX_DELIM_DEPTH then
      begin
        AErrMsg := 'LFM delimiter nesting exceeds limit';
        Exit(False);
      end;
      DelimStack[DelimDepth] := Ch;
      Inc(DelimDepth);
      if Ch = '<' then
        Inc(CollDepth);
      PrevNonWs := Ch;
      Inc(I);
      Continue;
    end;

    if Ch in [')', ']', '>'] then
    begin
      PrevKwIsObjDecl := False;
      if DelimDepth <= 0 then
      begin
        AErrMsg := 'Unmatched closing delimiter in LFM';
        Exit(False);
      end;
      if ((Ch = ')') and (DelimStack[DelimDepth - 1] <> '(')) or
         ((Ch = ']') and (DelimStack[DelimDepth - 1] <> '[')) or
         ((Ch = '>') and (DelimStack[DelimDepth - 1] <> '<')) then
      begin
        AErrMsg := 'Mismatched delimiter in LFM';
        Exit(False);
      end;
      Dec(DelimDepth);
      if (Ch = '>') and (CollDepth > 0) then
        Dec(CollDepth);
      PrevNonWs := Ch;
      Inc(I);
      Continue;
    end;

    // Identifier / keyword token scan.
    if Ch in ['a'..'z', 'A'..'Z', '_'] then
    begin
      StartI := I;
      while (I <= Len) and (AText[I] in ['a'..'z', 'A'..'Z', '0'..'9', '_']) do
        Inc(I);
      Ident := LowerCase(Copy(AText, StartI, I - StartI));

      // Upstream LRSObjectTextToBinary bug #1: ProcessValue returns without advancing
      // on 'end' inside a list '(' ... ')', causing an infinite 100% CPU loop.
      // Check even after '.' because FPC TParser tokenizes '.' separately (e.g. '(.end').
      if (DelimDepth > 0) and (DelimStack[DelimDepth - 1] = '(') then
      begin
        if (Ident = 'end') or (Ident = 'object') or (Ident = 'inherited') or (Ident = 'inline') then
        begin
          AErrMsg := 'Unexpected keyword "' + Ident + '" inside LFM list value';
          Exit(False);
        end;
      end;

      // Upstream LRSObjectTextToBinary bug #2: 'object end' at top-level exits
      // ProcessObject without advancing past 'end', looping repeat..until TokenString=''.
      if PrevKwIsObjDecl and (Ident = 'end') then
      begin
        J := I;
        while (J <= Len) and (AText[J] in [#9, #10, #13, ' ']) do
          Inc(J);
        if J <= Len then NextNonWs := AText[J] else NextNonWs := #0;
        if NextNonWs <> ':' then
        begin
          AErrMsg := 'Malformed empty object declaration in LFM';
          Exit(False);
        end;
      end;

      if PrevNonWs <> '.' then
      begin
        if (Ident = 'object') or (Ident = 'inherited') or (Ident = 'inline') then
        begin
          PrevKwIsObjDecl := True;
          Inc(ObjDepth);
          if ObjDepth > MAX_OBJ_DEPTH then
          begin
            AErrMsg := 'LFM object nesting exceeds limit';
            Exit(False);
          end;
        end
        else
        begin
          PrevKwIsObjDecl := False;
          if (Ident = 'end') and (CollDepth = 0) and (ObjDepth > 0) then
            Dec(ObjDepth);
        end;
      end
      else
        PrevKwIsObjDecl := False;

      PrevNonWs := AText[I - 1];
      Continue;
    end;

    PrevKwIsObjDecl := False;
    PrevNonWs := Ch;
    Inc(I);
  end;

  if DelimDepth <> 0 then
  begin
    AErrMsg := 'Unclosed delimiter in LFM';
    Exit(False);
  end;
end;

function TLazFormReader.ReadStreamIntoForm(AStream: TStream; ARoot: TComponent): Int32;
const
  TPF0_MAGIC: array[0..3] of Byte = ($54, $50, $46, $30);
var
  Hdr: array[0..511] of Byte;
  ReadN, StartPos, I: Integer;
  TextLen: Int64;
  Prefix, ValErr: string;
  LfmText: RawByteString;
  BinStream: TMemoryStream;
  ReadSrc: TStream;
  Reader: TReader;
  Frm: TCustomForm;
begin
  LazClearError;
  if (AStream = nil) or (ARoot = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'ReadStreamIntoForm: null stream or root');
    Exit(LAZ_ERR_INVALID);
  end;

  BinStream := nil;
  try
    AStream.Position := 0;
    ReadN := AStream.Read(Hdr[0], SizeOf(Hdr));
    if (ReadN >= 4) and CompareMem(@Hdr[0], @TPF0_MAGIC[0], 4) then
    begin
      AStream.Position := 0;
      ReadSrc := AStream;
    end
    else
    begin
      StartPos := 0;
      if (ReadN >= 3) and (Hdr[0] = $EF) and (Hdr[1] = $BB) and (Hdr[2] = $BF) then
        StartPos := 3;
      I := StartPos;
      while (I < ReadN) and (Hdr[I] in [9, 10, 13, 32]) do
        Inc(I);
      Prefix := '';
      while (I < ReadN) and (Length(Prefix) < 12) do
      begin
        Prefix := Prefix + Chr(Hdr[I]);
        Inc(I);
      end;
      Prefix := LowerCase(Prefix);
      if (Copy(Prefix, 1, 7) <> 'object ') and
         (Copy(Prefix, 1, 10) <> 'inherited ') and
         (Copy(Prefix, 1, 7) <> 'inline ') then
      begin
        LazSetError(LAZ_ERR_INVALID, 'Invalid LFM or TPF0 form resource header');
        Exit(LAZ_ERR_INVALID);
      end;

      TextLen := AStream.Size - StartPos;
      if TextLen <= 0 then
      begin
        LazSetError(LAZ_ERR_INVALID, 'Empty LFM form resource');
        Exit(LAZ_ERR_INVALID);
      end;
      SetLength(LfmText, TextLen);
      AStream.Position := StartPos;
      AStream.ReadBuffer(LfmText[1], TextLen);
      if not LazValidateLfmText(LfmText, ValErr) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'Invalid LFM syntax: ' + ValErr);
        Exit(LAZ_ERR_INVALID);
      end;

      BinStream := TMemoryStream.Create;
      AStream.Position := StartPos;
      LRSObjectTextToBinary(AStream, BinStream);
      BinStream.Position := 0;
      ReadSrc := BinStream;
    end;

    Reader := TReader.Create(ReadSrc, 4096);
    try
      Reader.OnFindComponentClass := @HandleFindComponentClass;
      Reader.OnPropertyNotFound := @HandlePropertyNotFound;
      Reader.OnFindMethod := @HandleFindMethod;
      Reader.OnError := @HandleError;

      if (ARoot is TCustomForm) and Application.Scaled and TCustomForm(ARoot).Scaled then
      begin
        Frm := TCustomForm(ARoot);
        // Reset empty form created via TForm.CreateNew (whose AfterConstruction already
        // ran AutoScale and stamped Font.Height for Monitor.PixelsPerInch) back to a clean
        // design-time state before streaming the LFM, matching TCustomForm.Create.
        Frm.PixelsPerInch := Frm.DesignTimePPI;
        Frm.Font.PixelsPerInch := Frm.DesignTimePPI;
        Frm.Font.Height := 0;
      end;

      BeginGlobalLoading;
      try
        Reader.ReadRootComponent(ARoot);
        {$IFDEF LCLGTK3}{$IFDEF LAZ_FEAT_EXT}
        {$IF lcl_major < 5}
        // Workaround for Lazarus 4.x GTK3 TGtk3SpinEdit.CreateWidget casting
        // TCustomFloatSpinEdit to TCustomSpinEdit (Round(Increment) = 0 -> GTK3 segfault).
        for I := 0 to ARoot.ComponentCount - 1 do
          if (ARoot.Components[I] is TCustomFloatSpinEdit) and
             (Abs(TCustomFloatSpinEdit(ARoot.Components[I]).Increment) < 1.0) then
            TCustomFloatSpinEdit(ARoot.Components[I]).Increment := 1.0;
        {$ENDIF}
        {$ENDIF}{$ENDIF}
        NotifyGlobalLoading;
      finally
        EndGlobalLoading;
      end;
      if (ARoot is TCustomForm) and Application.Scaled and TCustomForm(ARoot).Scaled then
      begin
        Frm := TCustomForm(ARoot);
        if (Frm.DesignTimePPI > 0) and (Frm.PixelsPerInch <> Frm.DesignTimePPI) then
          Frm.PixelsPerInch := Frm.DesignTimePPI;
        Frm.AutoScale;
      end;
    finally
      Reader.Free;
    end;
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, 'Failed to load form resource: ' + E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
  BinStream.Free;
end;

function laz_create(ClassName: PChar; Owner: TLazHandle): TLazHandle; LAZ_CALL;
var
  Cls: TComponentClass;
  Comp: TComponent;
begin
  Result := nil;
  LazClearError;
  if ClassName = nil then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_create: ClassName is null');
    Exit;
  end;
  try
    if SameText(string(ClassName), 'TStringList') then
    begin
      Result := TStringList.Create;
      Exit;
    end;
    Cls := LazFindRegisteredClass(string(ClassName));
    if Cls = nil then
    begin
      LazSetError(LAZ_ERR_NOT_FOUND, 'Unknown class: ' + string(ClassName));
      Exit;
    end;
    if (Owner <> nil) and (not (TObject(Owner) is TComponent)) then
    begin
      LazSetError(LAZ_ERR_INVALID, 'laz_create: Owner must be nil or TComponent');
      Exit;
    end;
    if Cls = TForm then
      Comp := TForm.CreateNew(TComponent(Owner))
    else
      Comp := Cls.Create(TComponent(Owner));
    Result := Comp;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_create_control(ClassName: PChar; Owner, Parent: TLazHandle): TLazHandle; LAZ_CALL;
var
  Obj: TObject;
begin
  Result := laz_create(ClassName, Owner);
  if (Result <> nil) and (Parent <> nil) then
  begin
    try
      Obj := TObject(Result);
      if (Obj is TControl) and (TObject(Parent) is TWinControl) then
        TControl(Obj).Parent := TWinControl(Parent);
    except
      on E: Exception do
      begin
        LazSetError(LAZ_ERR_EXCEPTION, E.Message);
        TObject(Result).Free;
        Result := nil;
      end;
    end;
  end;
end;

{$IFDEF MSWINDOWS}
var
  GRealComboWndProc: Windows.WNDPROC = nil;

function LazComboFixWndProc(Window: HWND; Msg: UINT; WParam: Windows.WPARAM;
  LParam: Windows.LPARAM): Windows.LRESULT; stdcall;
begin
  if Msg = WM_NCDESTROY then
  begin
    if Assigned(GRealComboWndProc) then
      Result := Windows.CallWindowProcW(GRealComboWndProc, Window, Msg, WParam, LParam)
    else
      Result := Windows.DefWindowProcW(Window, Msg, WParam, LParam);
    Win32Proc.DisposeWindowInfo(Window);
    Windows.RemovePropW(Window, 'WinControl');
    Exit;
  end;
  if Assigned(GRealComboWndProc) then
    Result := Windows.CallWindowProcW(GRealComboWndProc, Window, Msg, WParam, LParam)
  else
    Result := Windows.DefWindowProcW(Window, Msg, WParam, LParam);
end;

procedure FixWin32ComboBoxTreeBeforeFree(Obj: TObject);
var
  I: Integer;
  Comp: TComponent;
  WC: TWinControl;
  Cls: Windows.TWndClassW;
  ClsBuf: array[0..63] of WideChar;
  ClsLen: Integer;
  ClsName: UnicodeString;
begin
  if Obj = nil then Exit;
  if Obj is TWinControl then
  begin
    WC := TWinControl(Obj);
    for I := 0 to WC.ControlCount - 1 do
      FixWin32ComboBoxTreeBeforeFree(WC.Controls[I]);
  end;
  if Obj is TComponent then
  begin
    Comp := TComponent(Obj);
    for I := 0 to Comp.ComponentCount - 1 do
      if (not (Comp.Components[I] is TControl)) or (TControl(Comp.Components[I]).Parent = nil) then
        FixWin32ComboBoxTreeBeforeFree(Comp.Components[I]);
  end;
  if (Obj is TCustomComboBox) and TWinControl(Obj).HandleAllocated then
  begin
    WC := TWinControl(Obj);
    ClsLen := Windows.GetClassNameW(WC.Handle, @ClsBuf[0], Length(ClsBuf));
    SetString(ClsName, PWideChar(@ClsBuf[0]), ClsLen);
    // LAB-03: LCL registers DLL combobox classes as 'LCLComboBox<HInstanceHex>' (e.g. 'LCLComboBox0000000110000000'),
    // so prefix-match 'LCLComboBox' as well as standard 'ComboBox'.
    if SameText(Copy(string(ClsName), 1, 11), 'LCLComboBox') or SameText(string(ClsName), 'ComboBox') then
    begin
      if not Assigned(GRealComboWndProc) then
      begin
        FillChar(Cls, SizeOf(Cls), 0);
        if Windows.GetClassInfoW(0, 'COMBOBOX', @Cls) then
          GRealComboWndProc := Cls.lpfnWndProc;
      end;
      if Assigned(GRealComboWndProc) and
         (PtrUInt(Windows.GetWindowLongPtrW(WC.Handle, GWL_WNDPROC)) <> PtrUInt(@LazComboFixWndProc)) then
        Windows.SetWindowLongPtrW(WC.Handle, GWL_WNDPROC, PtrInt(@LazComboFixWndProc));
    end;
  end;
end;
{$ENDIF}

procedure laz_free(Obj: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  if Obj = nil then Exit;
  try
    {$IFDEF MSWINDOWS}
    FixWin32ComboBoxTreeBeforeFree(TObject(Obj));
    {$ENDIF}
    TObject(Obj).Free;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_load_lfm_file(FormObj: TLazHandle; FilePath: PChar): Int32; LAZ_CALL;
var
  FS: TFileStream;
  Loader: TLazFormReader;
begin
  LazClearError;
  if (FormObj = nil) or (FilePath = nil) or not (TObject(FormObj) is TComponent) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_load_lfm_file: invalid arguments');
    Exit(LAZ_ERR_INVALID);
  end;
  Loader := TLazFormReader.Create;
  try
    try
      FS := TFileStream.Create(string(FilePath), fmOpenRead or fmShareDenyNone);
      try
        Result := Loader.ReadStreamIntoForm(FS, TComponent(FormObj));
      finally
        FS.Free;
      end;
    except
      on E: Exception do
      begin
        LazSetError(LAZ_ERR_EXCEPTION, E.Message);
        Result := LAZ_ERR_EXCEPTION;
      end;
    end;
  finally
    Loader.Free;
  end;
end;

function laz_load_lfm_memory(FormObj: TLazHandle; Data: Pointer; DataLen: Int32): Int32; LAZ_CALL;
var
  MS: TMemoryStream;
  Loader: TLazFormReader;
begin
  LazClearError;
  if (FormObj = nil) or (Data = nil) or (DataLen <= 0) or not (TObject(FormObj) is TComponent) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_load_lfm_memory: invalid arguments');
    Exit(LAZ_ERR_INVALID);
  end;
  Loader := nil;
  MS := nil;
  try
    try
      Loader := TLazFormReader.Create;
      MS := TMemoryStream.Create;
      MS.WriteBuffer(Data^, DataLen);
      MS.Position := 0;
      Result := Loader.ReadStreamIntoForm(MS, TComponent(FormObj));
    except
      on E: Exception do
      begin
        LazSetError(LAZ_ERR_EXCEPTION, E.Message);
        Result := LAZ_ERR_EXCEPTION;
      end;
    end;
  finally
    MS.Free;
    Loader.Free;
  end;
end;

function JsonEscape(const S: string): string;
var
  I: SizeInt;
  Ch: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    Ch := S[I];
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8:  Result := Result + '\b';
      #9:  Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(Ch) >= 32 then
        Result := Result + Ch;
    end;
  end;
end;

function laz_export_rtti_json: PChar; LAZ_CALL;
var
  SB: TStringList;
  I, J, K, PropCount: Integer;
  Cls: TComponentClass;
  PropList: PPropList;
  PI: PPropInfo;
  PT: PTypeInfo;
  TD: PTypeData;
  KindStr, TypeNameStr, EnumStr, ParentName, RoStr, IsCtrl, IsWinCtrl, Line: string;
  FirstProp, FirstEnum: Boolean;
begin
  Result := PChar('{}');
  LazClearError;
  SB := TStringList.Create;
  try
    SB.LineBreak := #10;
    SB.Add('{');
    SB.Add('  "abi_version": ' + IntToStr(LAZ_ABI_VER) + ',');
    SB.Add('  "class_count": ' + IntToStr(GClassMap.Count) + ',');
    SB.Add('  "classes": [');

    for I := 0 to GClassMap.Count - 1 do
    begin
      Cls := GClassMap.Data[I];
      if Cls.ClassParent <> nil then
        ParentName := Cls.ClassParent.ClassName
      else
        ParentName := '';
      if Cls.InheritsFrom(TControl) then IsCtrl := 'true' else IsCtrl := 'false';
      if Cls.InheritsFrom(TWinControl) then IsWinCtrl := 'true' else IsWinCtrl := 'false';

      SB.Add('    {');
      SB.Add('      "name": "' + JsonEscape(Cls.ClassName) + '",');
      SB.Add('      "parent": "' + JsonEscape(ParentName) + '",');
      SB.Add('      "is_control": ' + IsCtrl + ',');
      SB.Add('      "is_wincontrol": ' + IsWinCtrl + ',');
      SB.Add('      "props": [');

      PropCount := GetPropList(Cls.ClassInfo, TypInfo.tkProperties + [TypInfo.tkMethod], nil);
      if PropCount > 0 then
      begin
        GetMem(PropList, PropCount * SizeOf(PPropInfo));
        try
          GetPropList(Cls.ClassInfo, TypInfo.tkProperties + [TypInfo.tkMethod], PropList, True);
          FirstProp := True;
          for J := 0 to PropCount - 1 do
          begin
            PI := PropList^[J];
            if (PI = nil) or (PI^.PropType = nil) then Continue;
            PT := PI^.PropType;
            TypeNameStr := string(PT^.Name);
            EnumStr := '';

            case PT^.Kind of
              TypInfo.tkBool:
                KindStr := 'bool';
              TypInfo.tkInteger, TypInfo.tkInt64, TypInfo.tkQWord, TypInfo.tkChar, TypInfo.tkWChar:
                KindStr := 'int';
              TypInfo.tkFloat:
                KindStr := 'float';
              TypInfo.tkSString, TypInfo.tkLString, TypInfo.tkAString, TypInfo.tkWString, TypInfo.tkUString:
                KindStr := 'str';
              TypInfo.tkEnumeration:
                begin
                  if (PT = TypeInfo(Boolean)) or SameText(TypeNameStr, 'Boolean') then
                    KindStr := 'bool'
                  else
                  begin
                    KindStr := 'enum';
                    TD := GetTypeData(PT);
                    if (TD <> nil) and (TD^.MaxValue >= TD^.MinValue) and ((TD^.MaxValue - TD^.MinValue) <= 64) then
                    begin
                      EnumStr := ', "enums": [';
                      FirstEnum := True;
                      for K := TD^.MinValue to TD^.MaxValue do
                      begin
                        if not FirstEnum then EnumStr := EnumStr + ', ';
                        EnumStr := EnumStr + '"' + JsonEscape(GetEnumName(PT, K)) + '"';
                        FirstEnum := False;
                      end;
                      EnumStr := EnumStr + ']';
                    end;
                  end;
                end;
              TypInfo.tkSet:
                KindStr := 'set';
              TypInfo.tkClass:
                KindStr := 'obj';
              TypInfo.tkMethod:
                KindStr := 'event';
            else
              Continue;
            end;

            if PI^.SetProc = nil then RoStr := 'true' else RoStr := 'false';
            Line := '        {"name": "' + JsonEscape(string(PI^.Name)) +
                    '", "kind": "' + KindStr +
                    '", "type": "' + JsonEscape(TypeNameStr) +
                    '", "ro": ' + RoStr + EnumStr + '}';
            if not FirstProp then
              SB[SB.Count - 1] := SB[SB.Count - 1] + ',';
            SB.Add(Line);
            FirstProp := False;
          end;
        finally
          FreeMem(PropList);
        end;
      end;

      SB.Add('      ]');
      if I < GClassMap.Count - 1 then
        SB.Add('    },')
      else
        SB.Add('    }');
    end;

    SB.Add('  ]');
    SB.Add('}');
    Result := LazRetStr(SB.Text);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
  SB.Free;
end;

initialization
  RegisterBuiltInClasses;

finalization
  FreeAndNil(GClassMap);

end.
