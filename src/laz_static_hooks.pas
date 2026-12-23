unit laz_static_hooks;

{$mode objfpc}{$H+}
{$I laz_abi.inc}

// ============================================================================
// Static-trim lazy registration coordinator (used ONLY under -dLAZ_STATIC_LIB).
// Zero dependencies on optional LCL packages so core lazcpp_static.lib/.a can
// dead-strip unused widget groups (Grids, Shell, SynEdit, TAChart, etc.).
// ============================================================================

interface

uses
  Classes, SysUtils, laz_types;

{$IFDEF LAZ_STATIC_LIB}
type
  TLazStaticProc = procedure;
  TLazStaticMethodHandler = function(Obj: TObject; const MName: string; ArgArr: PLazVal;
    ArgCount: Int32; OutRet: PLazVal; out Handled: Boolean): Int32;

  TLazGridGetCellProc = function(Grid: TLazHandle; Col, Row: Int32): PChar;
  TLazGridSetCellProc = procedure(Grid: TLazHandle; Col, Row: Int32; Value: PChar);
  TLazGridSetSizeProc = procedure(Grid: TLazHandle; Idx, SizePx: Int32);
  TLazGridClearProc = procedure(Grid: TLazHandle);
  TLazVleSetProc = procedure(Vle: TLazHandle; Key, Value: PChar);
  TLazVleGetProc = function(Vle: TLazHandle; Key: PChar): PChar;
  TLazOnSelectCellProc = function(Obj: TLazHandle; Cb: TLazSelectCellCb;
    UserData: Pointer; Dtor: TLazDtorCb): Int32;
  TLazOnDrawCellProc = function(Obj: TLazHandle; Cb: TLazDrawCellCb;
    UserData: Pointer; Dtor: TLazDtorCb): Int32;
  TLazDtpGetUnixProc = function(DtpObj: TLazHandle): Int64;
  TLazDtpSetUnixProc = procedure(DtpObj: TLazHandle; UnixTime: Int64);

var
  GLazStaticPreWidgetSetFini: TLazStaticProc = nil;
  GLazStaticGridGetCell: TLazGridGetCellProc = nil;
  GLazStaticGridSetCell: TLazGridSetCellProc = nil;
  GLazStaticGridSetColWidth: TLazGridSetSizeProc = nil;
  GLazStaticGridSetRowHeight: TLazGridSetSizeProc = nil;
  GLazStaticGridClear: TLazGridClearProc = nil;
  GLazStaticVleSetValue: TLazVleSetProc = nil;
  GLazStaticVleGetValue: TLazVleGetProc = nil;
  GLazStaticOnSelectCell: TLazOnSelectCellProc = nil;
  GLazStaticOnDrawCell: TLazOnDrawCellProc = nil;
  GLazStaticDtpGetUnix: TLazDtpGetUnixProc = nil;
  GLazStaticDtpSetUnix: TLazDtpSetUnixProc = nil;

procedure LazStaticLock;
procedure LazStaticUnlock;
procedure LazStaticRunInitOnce(AInit, AFini: TLazStaticProc);
procedure LazStaticRunPendingFinis;
procedure LazStaticRegisterMethodHandler(H: TLazStaticMethodHandler);
function LazStaticDispatchMethod(Obj: TObject; const MName: string; ArgArr: PLazVal;
  ArgCount: Int32; OutRet: PLazVal; out Handled: Boolean): Int32;
function LazInheritsByName(Cls: TClass; const TargetName: string): Boolean;

procedure LazStaticDrainRegQueue; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
  external name {$IF DEFINED(CPU386) AND DEFINED(MSWINDOWS)}'_laz_static_drain_reg@0'
                {$ELSEIF DEFINED(DARWIN)}'_laz_static_drain_reg'
                {$ELSE}'laz_static_drain_reg'{$ENDIF};
{$ENDIF}

implementation

{$IFDEF LAZ_STATIC_LIB}
uses
  SyncObjs;

var
  GStaticLock: TCriticalSection = nil;
  GInitedProcs: array of TLazStaticProc;
  GFiniStack: array of TLazStaticProc;
  GMethodHandlers: array of TLazStaticMethodHandler;

procedure LazStaticLock;
begin
  if GStaticLock <> nil then
    GStaticLock.Acquire;
end;

procedure LazStaticUnlock;
begin
  if GStaticLock <> nil then
    GStaticLock.Release;
end;

procedure LazStaticRunInitOnce(AInit, AFini: TLazStaticProc);
var
  I, N: Integer;
begin
  LazStaticLock;
  try
    if AInit <> nil then
    begin
      for I := 0 to High(GInitedProcs) do
        if GInitedProcs[I] = AInit then
          Exit;
      N := Length(GInitedProcs);
      SetLength(GInitedProcs, N + 1);
      GInitedProcs[N] := AInit;
      if AFini <> nil then
      begin
        N := Length(GFiniStack);
        SetLength(GFiniStack, N + 1);
        GFiniStack[N] := AFini;
      end;
      AInit();
      Exit;
    end;
    if AFini <> nil then
    begin
      for I := 0 to High(GFiniStack) do
        if GFiniStack[I] = AFini then
          Exit;
      N := Length(GFiniStack);
      SetLength(GFiniStack, N + 1);
      GFiniStack[N] := AFini;
    end;
  finally
    LazStaticUnlock;
  end;
end;

procedure LazStaticRunPendingFinis;
var
  I: Integer;
  P: TLazStaticProc;
begin
  LazStaticLock;
  try
    for I := High(GFiniStack) downto 0 do
    begin
      P := GFiniStack[I];
      GFiniStack[I] := nil;
      if P <> nil then
        try
          P();
        except
        end;
    end;
    SetLength(GFiniStack, 0);
    SetLength(GInitedProcs, 0);
  finally
    LazStaticUnlock;
  end;
end;

procedure LazStaticRegisterMethodHandler(H: TLazStaticMethodHandler);
var
  I, N: Integer;
begin
  if H = nil then Exit;
  LazStaticLock;
  try
    for I := 0 to High(GMethodHandlers) do
      if GMethodHandlers[I] = H then
        Exit;
    N := Length(GMethodHandlers);
    SetLength(GMethodHandlers, N + 1);
    GMethodHandlers[N] := H;
  finally
    LazStaticUnlock;
  end;
end;

function LazStaticDispatchMethod(Obj: TObject; const MName: string; ArgArr: PLazVal;
  ArgCount: Int32; OutRet: PLazVal; out Handled: Boolean): Int32;
var
  I: Integer;
  Snap: array of TLazStaticMethodHandler;
begin
  Handled := False;
  Result := LAZ_OK;
  LazStaticLock;
  try
    Snap := Copy(GMethodHandlers, 0, Length(GMethodHandlers));
  finally
    LazStaticUnlock;
  end;
  for I := 0 to High(Snap) do
  begin
    Result := Snap[I](Obj, MName, ArgArr, ArgCount, OutRet, Handled);
    if Handled then
      Exit;
  end;
end;

function LazInheritsByName(Cls: TClass; const TargetName: string): Boolean;
begin
  Result := False;
  while Cls <> nil do
  begin
    if SameText(Cls.ClassName, TargetName) then
      Exit(True);
    Cls := Cls.ClassParent;
  end;
end;

initialization
  GStaticLock := TCriticalSection.Create;

finalization
  FreeAndNil(GStaticLock);
{$ENDIF}

end.
