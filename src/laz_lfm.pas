unit laz_lfm;

{$mode objfpc}{$H+}
{$I laz_abi.inc}
{$IFDEF LAZ_USE_GENERATED_FEATURES}{$I laz_active_features.inc}{$ELSE}{$I laz_features.inc}{$ENDIF}

interface

uses
  Classes, SysUtils, TypInfo, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, Menus,
  LResources, laz_types{$IFDEF LAZ_STATIC_LIB}, laz_static_hooks{$ENDIF}
  {$IFNDEF LAZ_STATIC_LIB}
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
  {$IFDEF LAZ_HAS_3RDPARTY}{$I laz_3rdparty_uses.inc}{$ENDIF}
  {$ENDIF};

function LazFindRegisteredClass(const AClassName: string): TComponentClass;
{$IFDEF LAZ_STATIC_LIB}
procedure LazStaticEnsureClassMap;
procedure LazStaticRegClass(C: TComponentClass);
{$ENDIF}

function laz_create(ClassName: PChar; Owner: TLazHandle): TLazHandle; LAZ_CALL;
function laz_create_control(ClassName: PChar; Owner, Parent: TLazHandle): TLazHandle; LAZ_CALL;
procedure laz_free(Obj: TLazHandle); LAZ_CALL;
function laz_load_lfm_file(FormObj: TLazHandle; FilePath: PChar): Int32; LAZ_CALL;
function laz_load_lfm_memory(FormObj: TLazHandle; Data: Pointer; DataLen: Int32): Int32; LAZ_CALL;
function laz_export_rtti_json: PChar; LAZ_CALL;

implementation

uses
  fgl, ImgList, laz_ops{$IFDEF MSWINDOWS}, Windows, Win32Proc{$ENDIF}{$IFDEF LCLGTK3}, LCLVersion{$ENDIF};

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

procedure RegisterCoreClasses;
begin
  if GClassMap <> nil then Exit;
  GClassMap := TClassMap.Create;
  GClassMap.Sorted := True;
  // Feature: core (always enabled - 23 essential LCL classes)
  RegClasses([
    TForm, TFrame,
    TPanel, TGroupBox, TScrollBox, TSplitter, TPageControl, TTabSheet,
    TPaintBox, TImage,
    TButton, TLabel, TEdit, TMemo,
    TCheckBox, TRadioButton, TListBox, TComboBox,
    TMainMenu, TPopupMenu, TMenuItem, TStatusBar, TTimer
  ]);
end;

{$IFDEF LAZ_STATIC_LIB}
procedure LazStaticEnsureClassMap;
begin
  LazStaticLock;
  try
    RegisterCoreClasses;
  finally
    LazStaticUnlock;
  end;
end;

procedure LazStaticRegClass(C: TComponentClass);
begin
  LazStaticLock;
  try
    RegisterCoreClasses;
    RegClass(C);
  finally
    LazStaticUnlock;
  end;
end;
{$ENDIF}

procedure RegisterBuiltInClasses;
begin
  {$IFDEF LAZ_STATIC_LIB}
  RegisterCoreClasses;
  {$ELSE}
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
  {$ENDIF}
end;

function LazFindRegisteredClass(const AClassName: string): TComponentClass;
var
  Idx: Integer;
begin
  {$IFDEF LAZ_STATIC_LIB}
  LazStaticDrainRegQueue;
  LazStaticLock;
  try
    RegisterCoreClasses;
    Result := nil;
    if GClassMap.Find(UpperCase(AClassName), Idx) then
      Result := GClassMap.Data[Idx];
  finally
    LazStaticUnlock;
  end;
  Exit;
  {$ENDIF}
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

function LazValidateTPF0BinaryProp(const AObjClassName, APropName: string;
  AData: TMemoryStream; out AErrMsg: string): Boolean;
const
  MAX_BIN_PROP_BYTES = Int64(128) * 1024 * 1024;
  MAX_IMGLIST_DIM    = 4096;
  MAX_IMGLIST_COUNT  = 16384;
  MAX_IMGLIST_BYTES  = Int64(64) * 1024 * 1024;
  MAX_IMGLIST_RES    = 64;
  MAX_TREE_NODES     = 100000;
  MAX_TREE_DEPTH     = 256;
  MAX_LIST_ITEMS     = 100000;
  MAX_LIST_SUBITEMS  = 10000;
  MAX_CHECKS_COUNT   = 1000000;
  DELPHI_NODE_DATA_INFO_SIZE = 30;
  LCL_TREE_STREAM_ID = -7;

  function ReadBufLE16(const B: array of Byte; Off: Integer): Word; inline;
  begin
    Result := Word(B[Off]) or (Word(B[Off + 1]) shl 8);
  end;

  function ReadBufLE32(const B: array of Byte; Off: Integer): LongWord; inline;
  begin
    Result := LongWord(B[Off]) or
              (LongWord(B[Off + 1]) shl 8) or
              (LongWord(B[Off + 2]) shl 16) or
              (LongWord(B[Off + 3]) shl 24);
  end;

  function ReadBufLE64(const B: array of Byte; Off: Integer): Int64; inline;
  begin
    Result := Int64(ReadBufLE32(B, Off)) or (Int64(ReadBufLE32(B, Off + 4)) shl 32);
  end;

  function ReadExact(S: TStream; var Buf; Count: Int64): Boolean;
  begin
    Result := (Count >= 0) and (Count <= High(LongInt)) and (S.Position >= 0) and
              (S.Size - S.Position >= Count) and
              ((Count = 0) or (S.Read(Buf, Integer(Count)) = Count));
  end;

  function ReadSlice(Src: TStream; Offset, Len: Int64; out Slice: TMemoryStream): Boolean;
  begin
    Slice := nil;
    if (Offset < 0) or (Len < 0) or (Len > MAX_BIN_PROP_BYTES) or
       (Offset > Src.Size) or (Len > Src.Size - Offset) then
      Exit(False);
    Slice := TMemoryStream.Create;
    try
      if Len > 0 then
      begin
        Src.Position := Offset;
        Slice.CopyFrom(Src, Len);
        Slice.Position := 0;
      end;
      Result := True;
    except
      Slice.Free;
      Slice := nil;
      raise;
    end;
  end;

  function ValidatePictureData(S: TStream): Boolean;
  var
    NameLen: Byte;
    GName: ShortString;
    Prefix: array[0..3] of Byte;
    ItemLen: LongWord;
    BodyStart: Int64;
    Sub: TMemoryStream;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if not ReadExact(S, NameLen, 1) then
    begin
      AErrMsg := 'truncated Picture.Data class name';
      Exit;
    end;
    SetLength(GName, NameLen);
    if (NameLen > 0) and not ReadExact(S, GName[1], NameLen) then
    begin
      AErrMsg := 'truncated Picture.Data class name body';
      Exit;
    end;
    BodyStart := S.Position;
    if SameText(string(GName), 'TIcnsIcon') then
    begin
      if not ReadSlice(S, BodyStart, S.Size - BodyStart, Sub) then
      begin
        AErrMsg := 'invalid ICNS Picture.Data slice';
        Exit;
      end;
      try
        Result := LazValidateIcnsStream(Sub, AErrMsg);
      finally
        Sub.Free;
      end;
      Exit;
    end;
    if S.Size - BodyStart >= 4 then
    begin
      S.Position := BodyStart;
      if not ReadExact(S, Prefix[0], 4) then
      begin
        AErrMsg := 'truncated Picture.Data size prefix';
        Exit;
      end;
      ItemLen := ReadBufLE32(Prefix, 0);
      if (S.Size - S.Position = Int64(ItemLen)) then
      begin
        if ItemLen = 0 then
          Exit(True);
        if not ReadSlice(S, S.Position, Int64(ItemLen), Sub) then
        begin
          AErrMsg := 'Picture.Data size prefix out of range';
          Exit;
        end;
        try
          Result := LazValidateImageStream(Sub, AErrMsg);
        finally
          Sub.Free;
        end;
        Exit;
      end;
      // TPicture.ReadData tries FindByStreamFormat at BodyStart, and if nil,
      // skips 4 bytes (size prefix) and retries. Validate both offsets so a
      // mismatching 4-byte prefix cannot bypass image validation.
      if not ReadSlice(S, BodyStart, S.Size - BodyStart, Sub) then
      begin
        AErrMsg := 'invalid Picture.Data payload';
        Exit;
      end;
      try
        if not LazValidateImageStream(Sub, AErrMsg) then
          Exit;
      finally
        Sub.Free;
      end;
      if S.Size - (BodyStart + 4) > 0 then
      begin
        if not ReadSlice(S, BodyStart + 4, S.Size - (BodyStart + 4), Sub) then
        begin
          AErrMsg := 'invalid Picture.Data skipped payload';
          Exit;
        end;
        try
          if not LazValidateImageStream(Sub, AErrMsg) then
            Exit;
        finally
          Sub.Free;
        end;
      end;
      Result := True;
      Exit;
    end;
    if S.Size - BodyStart = 0 then
      Exit(True);
    if not ReadSlice(S, BodyStart, S.Size - BodyStart, Sub) then
    begin
      AErrMsg := 'invalid Picture.Data payload';
      Exit;
    end;
    try
      Result := LazValidateImageStream(Sub, AErrMsg);
    finally
      Sub.Free;
    end;
  end;

  function ValidateRasterData(S: TStream): Boolean;
  var
    Prefix: array[0..3] of Byte;
    ItemLen: LongWord;
    Sub: TMemoryStream;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if S.Size >= 4 then
    begin
      if not ReadExact(S, Prefix[0], 4) then
      begin
        AErrMsg := 'truncated graphic Data header';
        Exit;
      end;
      ItemLen := ReadBufLE32(Prefix, 0);
      if S.Size - S.Position = Int64(ItemLen) then
      begin
        if ItemLen = 0 then
          Exit(True);
        if not ReadSlice(S, S.Position, Int64(ItemLen), Sub) then
        begin
          AErrMsg := 'graphic Data size out of range';
          Exit;
        end;
        try
          Result := LazValidateImageStream(Sub, AErrMsg);
        finally
          Sub.Free;
        end;
        Exit;
      end;
      // Validate both raw stream (offset 0) and after skipping 4-byte size prefix.
      if not LazValidateImageStream(S, AErrMsg) then
        Exit;
      if S.Size > 4 then
      begin
        if not ReadSlice(S, 4, S.Size - 4, Sub) then
        begin
          AErrMsg := 'invalid graphic Data skipped payload';
          Exit;
        end;
        try
          if not LazValidateImageStream(Sub, AErrMsg) then
            Exit;
        finally
          Sub.Free;
        end;
      end;
      Result := True;
      Exit;
    end;
    Result := LazValidateImageStream(S, AErrMsg);
  end;

  function ValidateBmpAt(S: TStream; StartOff: Int64; RequireExactSize: Boolean; out NextOff: Int64): Boolean;
  var
    BmpHdr: array[0..13] of Byte;
    BfSize: LongWord;
    SliceLen: Int64;
    Sub: TMemoryStream;
  begin
    Result := False;
    NextOff := StartOff;
    if S.Size - StartOff < 26 then
    begin
      AErrMsg := 'truncated BMP inside ImageList';
      Exit;
    end;
    S.Position := StartOff;
    if not ReadExact(S, BmpHdr[0], 14) then
    begin
      AErrMsg := 'short read on BMP inside ImageList';
      Exit;
    end;
    if (BmpHdr[0] <> Ord('B')) or (BmpHdr[1] <> Ord('M')) then
    begin
      AErrMsg := 'expected BMP signature inside ImageList';
      Exit;
    end;
    BfSize := ReadBufLE32(BmpHdr, 2);
    if RequireExactSize then
    begin
      if (BfSize < 26) or (Int64(BfSize) > S.Size - StartOff) then
      begin
        AErrMsg := 'invalid BMP bfSize inside ImageList';
        Exit;
      end;
      SliceLen := Int64(BfSize);
    end
    else if (BfSize >= 26) and (Int64(BfSize) <= S.Size - StartOff) then
      SliceLen := Int64(BfSize)
    else
      SliceLen := S.Size - StartOff;
    if not ReadSlice(S, StartOff, SliceLen, Sub) then
    begin
      AErrMsg := 'invalid BMP slice inside ImageList';
      Exit;
    end;
    try
      Result := LazValidateImageStream(Sub, AErrMsg);
    finally
      Sub.Free;
    end;
    NextOff := StartOff + SliceLen;
  end;

  function ValidateLaz3Or4At(S: TStream): Boolean;
  var
    Sig: array[0..1] of Byte;
    Hdr12: array[0..11] of Byte;
    Comp8: array[0..7] of Byte;
    Cnt, W, H: LongWord;
    UncompBytes, CompSize: Int64;
    IsLaz4: Boolean;
  begin
    Result := False;
    if not ReadExact(S, Sig[0], 2) then
    begin
      AErrMsg := 'truncated ImageList signature';
      Exit;
    end;
    IsLaz4 := (Sig[0] = Ord('L')) and (Sig[1] = Ord('z'));
    if not IsLaz4 and not ((Sig[0] = Ord('L')) and (Sig[1] = Ord('i'))) then
    begin
      AErrMsg := 'unexpected ImageList resolution signature';
      Exit;
    end;
    if not ReadExact(S, Hdr12[0], 12) then
    begin
      AErrMsg := 'truncated ImageList header';
      Exit;
    end;
    Cnt := ReadBufLE32(Hdr12, 0);
    W := ReadBufLE32(Hdr12, 4);
    H := ReadBufLE32(Hdr12, 8);
    if (Cnt > MAX_IMGLIST_COUNT) or (W > MAX_IMGLIST_DIM) or (H > MAX_IMGLIST_DIM) then
    begin
      AErrMsg := 'ImageList dimensions or count exceed limit';
      Exit;
    end;
    if Cnt > 0 then
    begin
      if (W = 0) or (H = 0) then
      begin
        AErrMsg := 'ImageList has zero width or height';
        Exit;
      end;
      UncompBytes := Int64(Cnt) * Int64(W);
      if UncompBytes > MAX_IMGLIST_BYTES div Int64(H) then
      begin
        AErrMsg := 'ImageList uncompressed size exceeds limit';
        Exit;
      end;
      UncompBytes := UncompBytes * Int64(H);
      if UncompBytes > MAX_IMGLIST_BYTES div 4 then
      begin
        AErrMsg := 'ImageList RGBA buffer exceeds limit';
        Exit;
      end;
      UncompBytes := UncompBytes * 4;
    end
    else
      UncompBytes := 0;

    if not IsLaz4 then
    begin
      if (UncompBytes > S.Size - S.Position) then
      begin
        AErrMsg := 'ImageList LAZ3 payload truncated';
        Exit;
      end;
      S.Position := S.Position + UncompBytes;
    end
    else
    begin
      if Cnt = 0 then
        Exit(True);
      if not ReadExact(S, Comp8[0], 8) then
      begin
        AErrMsg := 'truncated ImageList LAZ4 compressed size';
        Exit;
      end;
      CompSize := ReadBufLE64(Comp8, 0);
      if (CompSize <= 0) or (CompSize > S.Size - S.Position) then
      begin
        AErrMsg := 'ImageList LAZ4 compressed size out of range';
        Exit;
      end;
      // Guard excessive expansion (> 1 MiB must stay within 256x compressed size).
      if (UncompBytes > 1024 * 1024) and (UncompBytes > CompSize * 256) then
      begin
        AErrMsg := 'ImageList LAZ4 expansion ratio exceeds limit';
        Exit;
      end;
      S.Position := S.Position + CompSize;
    end;
    Result := True;
  end;

  function ValidateImageListBitmap(S: TStream): Boolean;
  var
    Sig: array[0..1] of Byte;
    Hdr26: array[0..25] of Byte;
    CntW, W16, H16, Flags16: Word;
    Cnt32, W32, H32, ItemSize: LongWord;
    ItemSig: array[0..1] of Byte;
    D2Size, D2Count: LongInt;
    I: Integer;
    ItemStart, NextOff: Int64;
    HasMask: Boolean;
    Sub: TMemoryStream;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if S.Size < 2 then
    begin
      AErrMsg := 'truncated ImageList.Bitmap stream';
      Exit;
    end;
    if not ReadExact(S, Sig[0], 2) then
    begin
      AErrMsg := 'truncated ImageList.Bitmap signature';
      Exit;
    end;

    if ((Sig[0] = Ord('L')) and (Sig[1] = Ord('i'))) or
       ((Sig[0] = Ord('L')) and (Sig[1] = Ord('z'))) then
    begin
      S.Position := 0;
      Result := ValidateLaz3Or4At(S);
      Exit;
    end;

    if (Sig[0] = Ord('l')) and (Sig[1] = Ord('i')) then
    begin
      // SIG_LAZ2
      if not ReadExact(S, Hdr26[0], 12) then
      begin
        AErrMsg := 'truncated ImageList LAZ2 header';
        Exit;
      end;
      Cnt32 := ReadBufLE32(Hdr26, 0);
      W32 := ReadBufLE32(Hdr26, 4);
      H32 := ReadBufLE32(Hdr26, 8);
      if (Cnt32 > MAX_IMGLIST_COUNT) or (W32 > MAX_IMGLIST_DIM) or (H32 > MAX_IMGLIST_DIM) or
         ((Cnt32 > 0) and ((W32 = 0) or (H32 = 0))) then
      begin
        AErrMsg := 'ImageList LAZ2 dimensions or count exceed limit';
        Exit;
      end;
      for I := 0 to Integer(Cnt32) - 1 do
      begin
        if not ReadExact(S, Hdr26[0], 4) then
        begin
          AErrMsg := 'truncated ImageList LAZ2 item size';
          Exit;
        end;
        ItemSize := ReadBufLE32(Hdr26, 0);
        // Guard TCustomImageListResolution.DoReadLaz2 nil bmp dereference (Size <= 2).
        if (ItemSize <= 2) or (Int64(ItemSize) > S.Size - S.Position) then
        begin
          AErrMsg := 'invalid ImageList LAZ2 item size';
          Exit;
        end;
        ItemStart := S.Position;
        if not ReadExact(S, ItemSig[0], 2) then
        begin
          AErrMsg := 'truncated ImageList LAZ2 item signature';
          Exit;
        end;
        if ((ItemSig[0] = Ord('B')) and (ItemSig[1] = Ord('M'))) or
           ((ItemSig[0] = 137) and (ItemSig[1] = Ord('P'))) then
        begin
          if not ReadSlice(S, ItemStart, Int64(ItemSize), Sub) then
          begin
            AErrMsg := 'invalid ImageList LAZ2 item slice';
            Exit;
          end;
          try
            if not LazValidateImageStream(Sub, AErrMsg) then
              Exit;
          finally
            Sub.Free;
          end;
        end
        else if (ItemSig[0] = Ord('/')) and (ItemSig[1] = Ord('*')) then
        begin
          // DoReadLaz2 routes any '/*' prefix to TPixmap; validate XPM body here.
          if not ReadSlice(S, ItemStart, Int64(ItemSize), Sub) then
          begin
            AErrMsg := 'invalid ImageList LAZ2 XPM slice';
            Exit;
          end;
          try
            if not LazValidateXpmStream(Sub, 0, Int64(ItemSize), AErrMsg) then
              Exit;
          finally
            Sub.Free;
          end;
        end
        else
        begin
          AErrMsg := 'unsupported ImageList LAZ2 item format';
          Exit;
        end;
        S.Position := ItemStart + Int64(ItemSize);
      end;
      Result := True;
      Exit;
    end;

    if (Sig[0] = 1) and (Sig[1] = 0) then
    begin
      // SIG_LAZ1
      if not ReadExact(S, Hdr26[0], 2) then
      begin
        AErrMsg := 'truncated ImageList LAZ1 count';
        Exit;
      end;
      CntW := ReadBufLE16(Hdr26, 0);
      if CntW > MAX_IMGLIST_COUNT then
      begin
        AErrMsg := 'ImageList LAZ1 count exceeds limit';
        Exit;
      end;
      for I := 0 to Integer(CntW) - 1 do
      begin
        if not ReadExact(S, Hdr26[0], 4) then
        begin
          AErrMsg := 'truncated ImageList LAZ1 item size';
          Exit;
        end;
        ItemSize := ReadBufLE32(Hdr26, 0);
        if (Int64(ItemSize) < 2) or (Int64(ItemSize) > S.Size - S.Position) then
        begin
          AErrMsg := 'invalid ImageList LAZ1 item size';
          Exit;
        end;
        ItemStart := S.Position;
        if not ReadSlice(S, ItemStart, Int64(ItemSize), Sub) then
        begin
          AErrMsg := 'invalid ImageList LAZ1 item slice';
          Exit;
        end;
        try
          if not LazValidateImageStream(Sub, AErrMsg) then
            Exit;
        finally
          Sub.Free;
        end;
        S.Position := ItemStart + Int64(ItemSize);
      end;
      Result := True;
      Exit;
    end;

    if (Sig[0] = Ord('I')) and (Sig[1] = Ord('L')) then
    begin
      // SIG_D3 (Delphi image list)
      if not ReadExact(S, Hdr26[0], 26) then
      begin
        AErrMsg := 'truncated ImageList D3 header';
        Exit;
      end;
      CntW := ReadBufLE16(Hdr26, 2);
      W16 := ReadBufLE16(Hdr26, 8);
      H16 := ReadBufLE16(Hdr26, 10);
      Flags16 := ReadBufLE16(Hdr26, 16);
      HasMask := (Flags16 and 1) = 1;
      // Guard CreateImagesFromRawImage division by zero (Width=0 or Height=0).
      if (W16 = 0) or (H16 = 0) or (W16 > MAX_IMGLIST_DIM) or (H16 > MAX_IMGLIST_DIM) or
         (CntW > MAX_IMGLIST_COUNT) then
      begin
        AErrMsg := 'invalid ImageList D3 dimensions or count';
        Exit;
      end;
      if not ValidateBmpAt(S, S.Position, HasMask, NextOff) then
        Exit;
      if HasMask then
      begin
        if not ValidateBmpAt(S, NextOff, False, NextOff) then
          Exit;
      end;
      Result := True;
      Exit;
    end;

    // Legacy D2 stream (no signature)
    S.Position := 0;
    if not ReadExact(S, Hdr26[0], 8) then
    begin
      AErrMsg := 'truncated ImageList D2 header';
      Exit;
    end;
    D2Size := LongInt(ReadBufLE32(Hdr26, 0));
    D2Count := LongInt(ReadBufLE32(Hdr26, 4));
    if (D2Size < 8) or (Int64(D2Size) > S.Size) or (D2Count < 0) or (D2Count > MAX_IMGLIST_COUNT) then
    begin
      AErrMsg := 'invalid ImageList D2 header';
      Exit;
    end;
    if (D2Count > 0) or (S.Size > S.Position) then
      if not ValidateBmpAt(S, S.Position, False, NextOff) then
        Exit;
    Result := True;
  end;

  function ValidateImageListAdv(S: TStream): Boolean;
  var
    Sig: array[0..1] of Byte;
    ResBuf: array[0..3] of Byte;
    ResCount, I: LongInt;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if not ReadExact(S, Sig[0], 2) or (Sig[0] <> Ord('L')) or (Sig[1] <> Ord('i')) then
    begin
      AErrMsg := 'invalid ImageList.BitmapAdv signature';
      Exit;
    end;
    if not ReadExact(S, ResBuf[0], 4) then
    begin
      AErrMsg := 'truncated ImageList.BitmapAdv count';
      Exit;
    end;
    ResCount := LongInt(ReadBufLE32(ResBuf, 0));
    if (ResCount < 0) or (ResCount > MAX_IMGLIST_RES) then
    begin
      AErrMsg := 'ImageList.BitmapAdv resolution count out of range';
      Exit;
    end;
    for I := 0 to ResCount - 1 do
    begin
      if not ValidateLaz3Or4At(S) then
        Exit;
    end;
    Result := True;
  end;

  function ValidateTreeNodesData(S: TStream): Boolean;
  var
    Magic, NewCount, TotalNodes: LongInt;
    Ver: Word;
    Buf4: array[0..3] of Byte;
    Buf2: array[0..1] of Byte;

    function WalkLclNode(Depth: Integer): Boolean;
    var
      RecOld: TOldTreeNodeInfo;
      RecNew: TTreeNodeInfo;
      ChildCnt, TextLen, I: LongInt;
    begin
      Result := False;
      if Depth > MAX_TREE_DEPTH then
      begin
        AErrMsg := 'TreeView node nesting exceeds limit';
        Exit;
      end;
      Inc(TotalNodes);
      if TotalNodes > MAX_TREE_NODES then
      begin
        AErrMsg := 'TreeView node count exceeds limit';
        Exit;
      end;
      if Ver = 1 then
      begin
        if not ReadExact(S, RecOld, SizeOf(RecOld)) then
        begin
          AErrMsg := 'truncated TreeView old node record';
          Exit;
        end;
        ChildCnt := RecOld.Count;
        TextLen := RecOld.TextLen;
      end
      else
      begin
        if not ReadExact(S, RecNew, SizeOf(RecNew)) then
        begin
          AErrMsg := 'truncated TreeView node record';
          Exit;
        end;
        ChildCnt := RecNew.Count;
        TextLen := RecNew.TextLen;
      end;
      if (TextLen < 0) or (Int64(TextLen) > S.Size - S.Position) then
      begin
        AErrMsg := 'TreeView node text length out of range';
        Exit;
      end;
      if TextLen > 0 then
        S.Position := S.Position + Int64(TextLen);
      if (ChildCnt < 0) or (ChildCnt > MAX_TREE_NODES) then
      begin
        AErrMsg := 'TreeView child count out of range';
        Exit;
      end;
      for I := 0 to ChildCnt - 1 do
        if not WalkLclNode(Depth + 1) then
          Exit;
      Result := True;
    end;

    function WalkDelphiNode(Depth: Integer): Boolean;
    const
      MIN_DELPHI_NODE_SIZE = SizeOf(TDelphiNodeInfo) - 255;
      MAX_DELPHI_NODE_SIZE = SizeOf(TDelphiNodeInfo);
    var
      Rec: TDelphiNodeInfo;
      SizeVal, ChildCnt, I: LongInt;
    begin
      Result := False;
      if Depth > MAX_TREE_DEPTH then
      begin
        AErrMsg := 'TreeView Delphi node nesting exceeds limit';
        Exit;
      end;
      Inc(TotalNodes);
      if TotalNodes > MAX_TREE_NODES then
      begin
        AErrMsg := 'TreeView node count exceeds limit';
        Exit;
      end;
      if not ReadExact(S, Buf4[0], 4) then
      begin
        AErrMsg := 'truncated TreeView Delphi node size';
        Exit;
      end;
      SizeVal := LongInt(ReadBufLE32(Buf4, 0));
      // Validate Delphi node record size against TDelphiNodeInfo bounds.
      if (SizeVal < MIN_DELPHI_NODE_SIZE) or (SizeVal > MAX_DELPHI_NODE_SIZE) then
      begin
        AErrMsg := 'TreeView Delphi node size out of bounds';
        Exit;
      end;
      FillChar(Rec, SizeOf(Rec), 0);
      if not ReadExact(S, Rec, Int64(SizeVal)) then
      begin
        AErrMsg := 'truncated TreeView Delphi node payload';
        Exit;
      end;
      if Length(Rec.Text) > SizeVal - MIN_DELPHI_NODE_SIZE then
      begin
        AErrMsg := 'TreeView Delphi node text length exceeds record size';
        Exit;
      end;
      ChildCnt := Rec.Count;
      if (ChildCnt < 0) or (ChildCnt > MAX_TREE_NODES) then
      begin
        AErrMsg := 'TreeView Delphi child count out of range';
        Exit;
      end;
      for I := 0 to ChildCnt - 1 do
        if not WalkDelphiNode(Depth + 1) then
          Exit;
      Result := True;
    end;

  var
    I: LongInt;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    TotalNodes := 0;
    if not ReadExact(S, Buf4[0], 4) then
    begin
      AErrMsg := 'truncated TreeView Items.Data header';
      Exit;
    end;
    Magic := LongInt(ReadBufLE32(Buf4, 0));
    if Magic = LCL_TREE_STREAM_ID then
    begin
      if not ReadExact(S, Buf2[0], 2) then
      begin
        AErrMsg := 'truncated TreeView stream version';
        Exit;
      end;
      Ver := ReadBufLE16(Buf2, 0);
      if (Ver <> 1) and (Ver <> 2) then
      begin
        AErrMsg := 'unsupported TreeView stream version';
        Exit;
      end;
      if not ReadExact(S, Buf4[0], 4) then
      begin
        AErrMsg := 'truncated TreeView node count';
        Exit;
      end;
      NewCount := LongInt(ReadBufLE32(Buf4, 0));
      if (NewCount < 0) or (NewCount > MAX_TREE_NODES) then
      begin
        AErrMsg := 'TreeView node count out of range';
        Exit;
      end;
      for I := 0 to NewCount - 1 do
        if not WalkLclNode(1) then
          Exit;
    end
    else
    begin
      NewCount := Magic;
      if (NewCount < 0) or (NewCount > MAX_TREE_NODES) then
      begin
        AErrMsg := 'TreeView Delphi node count out of range';
        Exit;
      end;
      for I := 0 to NewCount - 1 do
        if not WalkDelphiNode(1) then
          Exit;
    end;
    Result := True;
  end;

  function ValidateTreeNodesDelphiNodeData(S: TStream): Boolean;
  var
    Sig: Byte;
    Buf4: array[0..3] of Byte;
    NewCount, TotalNodes, I: LongInt;

    function WalkNode(Depth: Integer): Boolean;
    var
      Rec: array[0..DELPHI_NODE_DATA_INFO_SIZE - 1] of Byte;
      RecSize, ChildCnt, J: LongInt;
      TextLen: Byte;
    begin
      Result := False;
      if Depth > MAX_TREE_DEPTH then
      begin
        AErrMsg := 'TreeView NodeData nesting exceeds limit';
        Exit;
      end;
      Inc(TotalNodes);
      if TotalNodes > MAX_TREE_NODES then
      begin
        AErrMsg := 'TreeView NodeData count exceeds limit';
        Exit;
      end;
      if not ReadExact(S, Buf4[0], 4) then
      begin
        AErrMsg := 'truncated TreeView NodeData record size';
        Exit;
      end;
      RecSize := LongInt(ReadBufLE32(Buf4, 0));
      if not ReadExact(S, Rec[0], DELPHI_NODE_DATA_INFO_SIZE) then
      begin
        AErrMsg := 'truncated TreeView NodeData record';
        Exit;
      end;
      ChildCnt := LongInt(ReadBufLE32(Rec, 24));
      TextLen := Rec[29];
      if (RecSize < DELPHI_NODE_DATA_INFO_SIZE) or (RecSize > DELPHI_NODE_DATA_INFO_SIZE + 255 * 2) or
         (Int64(TextLen) * 2 > S.Size - S.Position) then
      begin
        AErrMsg := 'TreeView NodeData text or record size out of range';
        Exit;
      end;
      S.Position := S.Position + Int64(TextLen) * 2;
      if (ChildCnt < 0) or (ChildCnt > MAX_TREE_NODES) then
      begin
        AErrMsg := 'TreeView NodeData child count out of range';
        Exit;
      end;
      for J := 0 to ChildCnt - 1 do
        if not WalkNode(Depth + 1) then
          Exit;
      Result := True;
    end;

  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    TotalNodes := 0;
    if not ReadExact(S, Sig, 1) or not ReadExact(S, Buf4[0], 4) then
    begin
      AErrMsg := 'truncated TreeView Items.NodeData header';
      Exit;
    end;
    NewCount := LongInt(ReadBufLE32(Buf4, 0));
    if (NewCount < 0) or (NewCount > MAX_TREE_NODES) then
    begin
      AErrMsg := 'TreeView NodeData count out of range';
      Exit;
    end;
    if Sig <> 3 then
      Exit(True);
    for I := 0 to NewCount - 1 do
      if not WalkNode(1) then
        Exit;
    Result := True;
  end;

  function ValidateListItemsData(S: TStream; IsLazData: Boolean): Boolean;
  const
    MAX_TOTAL_SUBITEMS = 200000;
  var
    Hdr8: array[0..7] of Byte;
    InfoBuf: array[0..19] of Byte;
    HeaderSize, TotalSubItems: Int64;
    ItemInfoSize, ItemCount, SubCount, StrLen, I, J: LongInt;
    ByteLen: Byte;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if not ReadExact(S, Hdr8[0], 8) then
    begin
      AErrMsg := 'truncated ListView Items data header';
      Exit;
    end;
    HeaderSize := Int64(LongInt(ReadBufLE32(Hdr8, 0)));
    ItemCount := LongInt(ReadBufLE32(Hdr8, 4));
    if (ItemCount < 0) or (ItemCount > MAX_LIST_ITEMS) then
    begin
      AErrMsg := 'ListView item count out of range';
      Exit;
    end;
    if IsLazData then
      ItemInfoSize := 16
    else
      ItemInfoSize := 20;
    TotalSubItems := 0;
    for I := 0 to ItemCount - 1 do
    begin
      if not ReadExact(S, InfoBuf[0], ItemInfoSize) then
      begin
        AErrMsg := 'truncated ListView item info';
        Exit;
      end;
      SubCount := LongInt(ReadBufLE32(InfoBuf, 12));
      if (SubCount < 0) or (SubCount > MAX_LIST_SUBITEMS) then
      begin
        AErrMsg := 'ListView subitem count out of range';
        Exit;
      end;
      Inc(TotalSubItems, SubCount);
      if TotalSubItems > MAX_TOTAL_SUBITEMS then
      begin
        AErrMsg := 'ListView total subitem count exceeds limit';
        Exit;
      end;
      if IsLazData then
      begin
        if not ReadExact(S, Hdr8[0], 4) then
        begin
          AErrMsg := 'truncated ListView caption length';
          Exit;
        end;
        StrLen := LongInt(ReadBufLE32(Hdr8, 0));
        if (StrLen < 0) or (Int64(StrLen) > S.Size - S.Position) then
        begin
          AErrMsg := 'ListView caption length out of range';
          Exit;
        end;
        S.Position := S.Position + Int64(StrLen);
        for J := 0 to SubCount - 1 do
        begin
          if not ReadExact(S, Hdr8[0], 4) then
          begin
            AErrMsg := 'truncated ListView subitem length';
            Exit;
          end;
          StrLen := LongInt(ReadBufLE32(Hdr8, 0));
          if (StrLen < 0) or (Int64(StrLen) > S.Size - S.Position) then
          begin
            AErrMsg := 'ListView subitem length out of range';
            Exit;
          end;
          S.Position := S.Position + Int64(StrLen);
        end;
      end
      else
      begin
        if not ReadExact(S, ByteLen, 1) or (Int64(ByteLen) > S.Size - S.Position) then
        begin
          AErrMsg := 'truncated ListView caption string';
          Exit;
        end;
        S.Position := S.Position + Int64(ByteLen);
        for J := 0 to SubCount - 1 do
        begin
          if not ReadExact(S, ByteLen, 1) or (Int64(ByteLen) > S.Size - S.Position) then
          begin
            AErrMsg := 'truncated ListView subitem string';
            Exit;
          end;
          S.Position := S.Position + Int64(ByteLen);
        end;
      end;
    end;
    if (HeaderSize > S.Position) and (S.Size - S.Position < TotalSubItems * 4) then
    begin
      AErrMsg := 'truncated ListView subitem image indices';
      Exit;
    end;
    Result := True;
  end;

  function ValidateChecksData(S: TStream; MaxVal: Byte): Boolean;
  var
    Buf4: array[0..3] of Byte;
    Chunk: array[0..1023] of Byte;
    ChecksCount, Rem, Take, I: LongInt;
  begin
    Result := False;
    if S.Size = 0 then
      Exit(True);
    S.Position := 0;
    if not ReadExact(S, Buf4[0], 4) then
    begin
      AErrMsg := 'truncated check state Data header';
      Exit;
    end;
    ChecksCount := LongInt(ReadBufLE32(Buf4, 0));
    if (ChecksCount < 0) or (ChecksCount > MAX_CHECKS_COUNT) or
       (Int64(ChecksCount) > S.Size - S.Position) then
    begin
      AErrMsg := 'check state count out of range';
      Exit;
    end;
    Rem := ChecksCount;
    while Rem > 0 do
    begin
      Take := Rem;
      if Take > SizeOf(Chunk) then
        Take := SizeOf(Chunk);
      if not ReadExact(S, Chunk[0], Take) then
      begin
        AErrMsg := 'truncated check state entries';
        Exit;
      end;
      for I := 0 to Take - 1 do
        if Chunk[I] > MaxVal then
        begin
          AErrMsg := 'check state value out of range';
          Exit;
        end;
      Dec(Rem, Take);
    end;
    Result := True;
  end;

  function EndsWithCI(const S, Suffix: string): Boolean;
  begin
    Result := (Length(S) >= Length(Suffix)) and
              (Copy(S, Length(S) - Length(Suffix) + 1, Length(Suffix)) = Suffix);
  end;

var
  LowProp: string;
  Cls: TComponentClass;
begin
  Result := True;
  AErrMsg := '';
  if (AData = nil) then
    Exit;
  LowProp := LowerCase(APropName);
  Cls := LazFindRegisteredClass(AObjClassName);

  if (LowProp = 'picture.data') or EndsWithCI(LowProp, '.picture.data') then
  begin
    Result := ValidatePictureData(AData);
    Exit;
  end;
  if (LowProp = 'glyph.data') or (LowProp = 'icon.data') or
     EndsWithCI(LowProp, '.glyph.data') or EndsWithCI(LowProp, '.icon.data') then
  begin
    Result := ValidateRasterData(AData);
    Exit;
  end;
  if (Cls <> nil) and Cls.InheritsFrom(TCustomImageList) then
  begin
    if LowProp = 'bitmap' then
    begin
      Result := ValidateImageListBitmap(AData);
      Exit;
    end;
    if LowProp = 'bitmapadv' then
    begin
      Result := ValidateImageListAdv(AData);
      Exit;
    end;
  end;
  if (Cls <> nil) and Cls.InheritsFrom(TCustomTreeView) then
  begin
    if LowProp = 'items.data' then
    begin
      Result := ValidateTreeNodesData(AData);
      Exit;
    end;
    if LowProp = 'items.nodedata' then
    begin
      Result := ValidateTreeNodesDelphiNodeData(AData);
      Exit;
    end;
  end;
  if (Cls <> nil) and Cls.InheritsFrom(TCustomListView) then
  begin
    if LowProp = 'items.data' then
    begin
      Result := ValidateListItemsData(AData, False);
      Exit;
    end;
    if LowProp = 'items.lazdata' then
    begin
      Result := ValidateListItemsData(AData, True);
      Exit;
    end;
  end;
  if LowProp = 'data' then
  begin
    if SameText(AObjClassName, 'TCheckListBox')
       {$IF DEFINED(LAZ_STATIC_LIB)} or ((Cls <> nil) and LazInheritsByName(Cls, 'TCustomCheckListBox'))
       {$ELSEIF DEFINED(LAZ_FEAT_EXT)} or ((Cls <> nil) and Cls.InheritsFrom(TCustomCheckListBox)) {$ENDIF} then
    begin
      Result := ValidateChecksData(AData, Ord(High(TCheckBoxState)));
      Exit;
    end;
    if SameText(AObjClassName, 'TCheckGroup') or
       ((Cls <> nil) and Cls.InheritsFrom(TCustomCheckGroup)) then
    begin
      Result := ValidateChecksData(AData, 3);
      Exit;
    end;
  end;
end;

function LazNeedsBinaryPropValidation(const AObjClassName, APropName: string): Boolean;
var
  LowProp: string;
  Cls: TComponentClass;
begin
  LowProp := LowerCase(APropName);
  if (LowProp = 'picture.data') or
     ((Length(LowProp) >= 13) and (Copy(LowProp, Length(LowProp) - 12, 13) = '.picture.data')) or
     (LowProp = 'glyph.data') or (LowProp = 'icon.data') or
     ((Length(LowProp) >= 11) and (Copy(LowProp, Length(LowProp) - 10, 11) = '.glyph.data')) or
     ((Length(LowProp) >= 10) and (Copy(LowProp, Length(LowProp) - 9, 10) = '.icon.data')) then
    Exit(True);
  Cls := LazFindRegisteredClass(AObjClassName);
  if (LowProp = 'bitmap') or (LowProp = 'bitmapadv') then
    Exit((Cls <> nil) and Cls.InheritsFrom(TCustomImageList));
  if (LowProp = 'items.data') or (LowProp = 'items.nodedata') or (LowProp = 'items.lazdata') then
    Exit((Cls <> nil) and (Cls.InheritsFrom(TCustomTreeView) or Cls.InheritsFrom(TCustomListView)));
  if LowProp = 'data' then
    Exit(SameText(AObjClassName, 'TCheckListBox') or SameText(AObjClassName, 'TCheckGroup') or
         {$IF DEFINED(LAZ_STATIC_LIB)} ((Cls <> nil) and LazInheritsByName(Cls, 'TCustomCheckListBox')) or
         {$ELSEIF DEFINED(LAZ_FEAT_EXT)} ((Cls <> nil) and Cls.InheritsFrom(TCustomCheckListBox)) or {$ENDIF}
         ((Cls <> nil) and Cls.InheritsFrom(TCustomCheckGroup)));
  Result := False;
end;

function LazValidateTPF0Stream(S: TStream; out AErrMsg: string): Boolean;
const
  TPF0_MAGIC: array[0..3] of Byte = ($54, $50, $46, $30);
  MAX_OBJ_DEPTH = 512;
  MAX_VAL_DEPTH = 256;
  MAX_BIN_BYTES = Int64(128) * 1024 * 1024;
var
  Magic: array[0..3] of Byte;

  function ReadByte(out B: Byte): Boolean;
  begin
    if S.Size - S.Position < 1 then
      Exit(False);
    Result := S.Read(B, 1) = 1;
  end;

  function PeekByte(out B: Byte): Boolean;
  begin
    if S.Size - S.Position < 1 then
      Exit(False);
    Result := S.Read(B, 1) = 1;
    if Result then
      S.Position := S.Position - 1;
  end;

  function ReadShortStr(out Str: string): Boolean;
  var
    L: Byte;
  begin
    Str := '';
    if not ReadByte(L) then
      Exit(False);
    if L = 0 then
      Exit(True);
    if S.Size - S.Position < L then
      Exit(False);
    SetLength(Str, L);
    Result := S.Read(Str[1], L) = L;
  end;

  function ReadDWordLE(out V: LongWord): Boolean;
  var
    B: array[0..3] of Byte;
  begin
    V := 0;
    if S.Size - S.Position < 4 then
      Exit(False);
    if S.Read(B[0], 4) <> 4 then
      Exit(False);
    V := LongWord(B[0]) or (LongWord(B[1]) shl 8) or
         (LongWord(B[2]) shl 16) or (LongWord(B[3]) shl 24);
    Result := True;
  end;

  function SkipN(Count: Int64): Boolean;
  begin
    if (Count < 0) or (S.Size - S.Position < Count) then
      Exit(False);
    S.Position := S.Position + Count;
    Result := True;
  end;

  function ValidateAllocByValue(VT: TValueType): Boolean;
  var
    B1: Byte;
    B2: array[0..1] of Byte;
    B4: array[0..3] of Byte;
    B8: array[0..7] of Byte;
    Val: Int64;
  begin
    Result := False;
    case VT of
      vaInt8:
        begin
          if not ReadByte(B1) then
          begin
            AErrMsg := 'truncated ImageList.AllocBy value';
            Exit;
          end;
          Val := ShortInt(B1);
        end;
      vaInt16:
        begin
          if (S.Size - S.Position < 2) or (S.Read(B2[0], 2) <> 2) then
          begin
            AErrMsg := 'truncated ImageList.AllocBy value';
            Exit;
          end;
          Val := SmallInt(Word(B2[0]) or (Word(B2[1]) shl 8));
        end;
      vaInt32:
        begin
          if (S.Size - S.Position < 4) or (S.Read(B4[0], 4) <> 4) then
          begin
            AErrMsg := 'truncated ImageList.AllocBy value';
            Exit;
          end;
          Val := LongInt(LongWord(B4[0]) or (LongWord(B4[1]) shl 8) or
                         (LongWord(B4[2]) shl 16) or (LongWord(B4[3]) shl 24));
        end;
      vaInt64, vaQWord:
        begin
          if (S.Size - S.Position < 8) or (S.Read(B8[0], 8) <> 8) then
          begin
            AErrMsg := 'truncated ImageList.AllocBy value';
            Exit;
          end;
          Val := Int64(QWord(B8[0]) or (QWord(B8[1]) shl 8) or
                       (QWord(B8[2]) shl 16) or (QWord(B8[3]) shl 24) or
                       (QWord(B8[4]) shl 32) or (QWord(B8[5]) shl 40) or
                       (QWord(B8[6]) shl 48) or (QWord(B8[7]) shl 56));
        end;
    else
      AErrMsg := 'ImageList.AllocBy must be an integer';
      Exit;
    end;
    // imglist.inc AllocData computes ACount mod FAllocBy (div-by-zero if <= 0)
    // and rounds ACount up (32-bit SetLength overflow risk if huge).
    if (Val <= 0) or (Val > 1024) then
    begin
      AErrMsg := 'ImageList.AllocBy out of range';
      Exit;
    end;
    Result := True;
  end;

  function WalkObject(Depth: Integer): Boolean; forward;

  function WalkValue(const AObjCls, APropName: string; ValDepth: Integer): Boolean;
  var
    TagByte: Byte;
    VT: TValueType;
    Cnt: LongWord;
    StrTmp: string;
    NextB: Byte;
    BinBuf: TMemoryStream;
    RegCls: TComponentClass;
  begin
    Result := False;
    if ValDepth > MAX_VAL_DEPTH then
    begin
      AErrMsg := 'TPF0 value nesting exceeds limit';
      Exit;
    end;
    if not ReadByte(TagByte) then
    begin
      AErrMsg := 'truncated TPF0 value tag';
      Exit;
    end;
    if TagByte > Ord(High(TValueType)) then
    begin
      AErrMsg := 'invalid TPF0 value tag';
      Exit;
    end;
    VT := TValueType(TagByte);
    if SameText(APropName, 'AllocBy') then
    begin
      RegCls := LazFindRegisteredClass(AObjCls);
      if SameText(AObjCls, 'TImageList') or
         ((RegCls <> nil) and RegCls.InheritsFrom(TCustomImageList)) then
      begin
        Result := ValidateAllocByValue(VT);
        Exit;
      end;
    end;
    case VT of
      vaNull, vaFalse, vaTrue, vaNil:
        Result := True;
      vaInt8:
        Result := SkipN(1);
      vaInt16:
        Result := SkipN(2);
      vaInt32, vaSingle:
        Result := SkipN(4);
      vaExtended:
        Result := SkipN(10);
      vaCurrency, vaDate, vaInt64, vaQWord:
        Result := SkipN(8);
      vaString, vaIdent:
        Result := ReadShortStr(StrTmp);
      vaLString, vaUTF8String:
        Result := ReadDWordLE(Cnt) and SkipN(Int64(Cnt));
      vaWString, vaUString:
        Result := ReadDWordLE(Cnt) and SkipN(Int64(Cnt) * 2);
      vaSet:
        begin
          while True do
          begin
            if not ReadShortStr(StrTmp) then
            begin
              AErrMsg := 'truncated TPF0 set value';
              Exit;
            end;
            if StrTmp = '' then
              Break;
          end;
          Result := True;
        end;
      vaBinary:
        begin
          if not ReadDWordLE(Cnt) or (Int64(Cnt) > MAX_BIN_BYTES) or
             (S.Size - S.Position < Int64(Cnt)) then
          begin
            AErrMsg := 'TPF0 binary property length out of range';
            Exit;
          end;
          if not LazNeedsBinaryPropValidation(AObjCls, APropName) then
          begin
            Result := SkipN(Int64(Cnt));
            Exit;
          end;
          BinBuf := TMemoryStream.Create;
          try
            if Cnt > 0 then
            begin
              BinBuf.CopyFrom(S, Int64(Cnt));
              BinBuf.Position := 0;
            end;
            if not LazValidateTPF0BinaryProp(AObjCls, APropName, BinBuf, AErrMsg) then
              Exit;
          finally
            BinBuf.Free;
          end;
          Result := True;
        end;
      vaList:
        begin
          while True do
          begin
            if not PeekByte(NextB) then
            begin
              AErrMsg := 'truncated TPF0 list';
              Exit;
            end;
            if NextB = Ord(vaNull) then
            begin
              ReadByte(NextB);
              Break;
            end;
            if not WalkValue(AObjCls, APropName, ValDepth + 1) then
              Exit;
          end;
          Result := True;
        end;
      vaCollection:
        begin
          while True do
          begin
            if not PeekByte(NextB) then
            begin
              AErrMsg := 'truncated TPF0 collection';
              Exit;
            end;
            if NextB = Ord(vaNull) then
            begin
              ReadByte(NextB);
              Break;
            end;
            if NextB in [Ord(vaInt8), Ord(vaInt16), Ord(vaInt32)] then
              if not WalkValue(AObjCls, APropName, ValDepth + 1) then
                Exit;
            if not ReadByte(NextB) or (NextB <> Ord(vaList)) then
            begin
              AErrMsg := 'malformed TPF0 collection item';
              Exit;
            end;
            while True do
            begin
              if not PeekByte(NextB) then
              begin
                AErrMsg := 'truncated TPF0 collection item';
                Exit;
              end;
              if NextB = Ord(vaNull) then
              begin
                ReadByte(NextB);
                Break;
              end;
              if not ReadShortStr(StrTmp) then
              begin
                AErrMsg := 'truncated TPF0 collection property name';
                Exit;
              end;
              if not WalkValue(AObjCls, StrTmp, ValDepth + 1) then
                Exit;
            end;
          end;
          Result := True;
        end;
    else
      AErrMsg := 'unsupported TPF0 value type';
      Result := False;
    end;
  end;

  function WalkObject(Depth: Integer): Boolean;
  var
    B, Flags: Byte;
    ObjCls, ObjName, PropName: string;
  begin
    Result := False;
    if Depth > MAX_OBJ_DEPTH then
    begin
      AErrMsg := 'TPF0 object nesting exceeds limit';
      Exit;
    end;
    if not PeekByte(B) then
    begin
      AErrMsg := 'truncated TPF0 object header';
      Exit;
    end;
    if (B and $F0) = $F0 then
    begin
      ReadByte(B);
      Flags := B and $0F;
      if (Flags and (1 shl Ord(ffChildPos))) <> 0 then
      begin
        if not PeekByte(B) or not (B in [Ord(vaInt8), Ord(vaInt16), Ord(vaInt32)]) then
        begin
          AErrMsg := 'invalid TPF0 child position value type';
          Exit;
        end;
        if not WalkValue('', '', 0) then
          Exit;
      end;
    end;
    if not ReadShortStr(ObjCls) or not ReadShortStr(ObjName) then
    begin
      AErrMsg := 'truncated TPF0 object class/name';
      Exit;
    end;
    // Properties
    while True do
    begin
      if not PeekByte(B) then
      begin
        AErrMsg := 'truncated TPF0 property list';
        Exit;
      end;
      if B = 0 then
      begin
        ReadByte(B);
        Break;
      end;
      if not ReadShortStr(PropName) then
      begin
        AErrMsg := 'truncated TPF0 property name';
        Exit;
      end;
      if not WalkValue(ObjCls, PropName, 0) then
        Exit;
    end;
    // Child objects
    while True do
    begin
      if not PeekByte(B) then
      begin
        AErrMsg := 'truncated TPF0 child object list';
        Exit;
      end;
      if B = 0 then
      begin
        ReadByte(B);
        Break;
      end;
      if not WalkObject(Depth + 1) then
        Exit;
    end;
    Result := True;
  end;

begin
  Result := False;
  AErrMsg := '';
  if S = nil then
  begin
    AErrMsg := 'null TPF0 stream';
    Exit;
  end;
  S.Position := 0;
  if (S.Size < 4) or (S.Read(Magic[0], 4) <> 4) or not CompareMem(@Magic[0], @TPF0_MAGIC[0], 4) then
  begin
    AErrMsg := 'invalid TPF0 signature';
    Exit;
  end;
  if not WalkObject(0) then
  begin
    if AErrMsg = '' then
      AErrMsg := 'malformed TPF0 stream';
    Exit;
  end;
  S.Position := 0;
  Result := True;
end;

const
  LAZ_MAX_LFM_TEXT_BYTES = Int64(128) * 1024 * 1024;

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
  {$IFDEF LAZ_STATIC_LIB}
  RegisterCoreClasses;
  LazStaticDrainRegQueue;
  {$ENDIF}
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
      if (TextLen <= 0) or (TextLen > LAZ_MAX_LFM_TEXT_BYTES) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'LFM form resource size out of range');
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

    if not LazValidateTPF0Stream(ReadSrc, ValErr) then
    begin
      LazSetError(LAZ_ERR_INVALID, 'Invalid LFM binary property: ' + ValErr);
      Exit(LAZ_ERR_INVALID);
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
        {$IFDEF LAZ_STATIC_LIB}
        for I := 0 to ARoot.ComponentCount - 1 do
          if LazInheritsByName(ARoot.Components[I].ClassType, 'TCustomFloatSpinEdit') and
             (GetPropInfo(ARoot.Components[I], 'Increment') <> nil) and
             (Abs(GetFloatProp(ARoot.Components[I], 'Increment')) < 1.0) then
            SetFloatProp(ARoot.Components[I], 'Increment', 1.0);
        {$ELSE}
        for I := 0 to ARoot.ComponentCount - 1 do
          if (ARoot.Components[I] is TCustomFloatSpinEdit) and
             (Abs(TCustomFloatSpinEdit(ARoot.Components[I]).Increment) < 1.0) then
            TCustomFloatSpinEdit(ARoot.Components[I]).Increment := 1.0;
        {$ENDIF}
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
        try
          TObject(Result).Free;
        except
        end;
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
  if (FormObj = nil) or (Data = nil) or (DataLen <= 0) or
     (Int64(DataLen) > LAZ_MAX_LFM_TEXT_BYTES) or
     not (TObject(FormObj) is TComponent) then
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
  ClassesSnap: array of TComponentClass;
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
  {$IFDEF LAZ_STATIC_LIB}
  LazStaticDrainRegQueue;
  LazStaticLock;
  try
    RegisterCoreClasses;
    SetLength(ClassesSnap, GClassMap.Count);
    for I := 0 to GClassMap.Count - 1 do
      ClassesSnap[I] := GClassMap.Data[I];
  finally
    LazStaticUnlock;
  end;
  {$ELSE}
  SetLength(ClassesSnap, GClassMap.Count);
  for I := 0 to GClassMap.Count - 1 do
    ClassesSnap[I] := GClassMap.Data[I];
  {$ENDIF}
  SB := TStringList.Create;
  try
    SB.LineBreak := #10;
    SB.Add('{');
    SB.Add('  "abi_version": ' + IntToStr(LAZ_ABI_VER) + ',');
    SB.Add('  "class_count": ' + IntToStr(Length(ClassesSnap)) + ',');
    SB.Add('  "classes": [');

    for I := 0 to High(ClassesSnap) do
    begin
      Cls := ClassesSnap[I];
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
      if I < High(ClassesSnap) then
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
  {$IFDEF LAZ_STATIC_LIB}
  LazStaticRunPendingFinis;
  {$ENDIF}
  FreeAndNil(GClassMap);

end.
