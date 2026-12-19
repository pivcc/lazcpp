unit laz_types;

{$mode objfpc}{$H+}
{$I laz_abi.inc}

interface

uses
  Classes, SysUtils;

const
  LAZ_ABI_VER = 1;

  LAZ_OK            = 0;
  LAZ_ERR_INVALID   = 1;
  LAZ_ERR_NOT_FOUND = 2;
  LAZ_ERR_TYPE      = 3;
  LAZ_ERR_EXCEPTION = 4;

  LAZ_ARG_INT   = 0;
  LAZ_ARG_FLOAT = 1;
  LAZ_ARG_STR   = 2;
  LAZ_ARG_OBJ   = 3;
  LAZ_ARG_BOOL  = 4;

type
  TLazHandle = Pointer;
  PLazHandle = ^TLazHandle;

  PLazVal = ^TLazVal;
  TLazVal = record
    Kind: Int32;
    Pad: Int32;
    case Integer of
      0: (I: Int64);
      1: (F: Double);
      2: (S: PChar);
      3: (Obj: TLazHandle);
  end;

  PLazAbiInfo = ^TLazAbiInfo;
  TLazAbiInfo = packed record
    StructSize: UInt32;
    AbiVersion: UInt32;
    PointerSize: UInt32;
    Flags: UInt32;
    VersionStr: PChar;
  end;

  TLazNotifyCb = procedure(Sender: TLazHandle; UserData: Pointer); LAZ_CALL;
  TLazDtorCb = procedure(UserData: Pointer); LAZ_CALL;
  TLazCloseCb = procedure(Sender: TLazHandle; Action: PInt32; UserData: Pointer); LAZ_CALL;
  TLazCloseQueryCb = procedure(Sender: TLazHandle; CanClose: PInt32; UserData: Pointer); LAZ_CALL;
  TLazKeyCb = procedure(Sender: TLazHandle; Key: PWord; Shift: UInt32; UserData: Pointer); LAZ_CALL;
  TLazMouseCb = procedure(Sender: TLazHandle; Button: Int32; Shift: UInt32; X, Y: Int32; UserData: Pointer); LAZ_CALL;
  TLazMouseWheelCb = procedure(Sender: TLazHandle; WheelDelta: Int32; Shift: UInt32;
    X, Y: Int32; Handled: PInt32; UserData: Pointer); LAZ_CALL;
  TLazSelectCellCb = procedure(Sender: TLazHandle; Col, Row: Int32; CanSelect: PInt32; UserData: Pointer); LAZ_CALL;
  TLazDrawCellCb = procedure(Sender, CanvasObj: TLazHandle; Col, Row, Left, Top, Right, Bottom: Int32;
    StateMask: UInt32; UserData: Pointer); LAZ_CALL;
  TLazTreeChangeCb = procedure(Sender: TLazHandle; Node: TLazHandle; UserData: Pointer); LAZ_CALL;
  TLazListSelectCb = procedure(Sender: TLazHandle; Item: TLazHandle; Selected: Int32; UserData: Pointer); LAZ_CALL;
  TLazListDataCb = procedure(Sender: TLazHandle; Item: TLazHandle; Index: Int32; UserData: Pointer); LAZ_CALL;
  TLazDropFilesCb = procedure(Sender: TLazHandle; Files: PPChar; Count: Int32; UserData: Pointer); LAZ_CALL;
  TLazUiTaskCb = procedure(UserData: Pointer); LAZ_CALL;

function LazRetStr(const S: string): PChar;
procedure LazClearError;
procedure LazSetError(Code: Int32; const Msg: string);
function LazGetLastErrorCode: Int32;
function LazGetLastErrorMsg: PChar;

function laz_abi_version: UInt32; LAZ_CALL;
function laz_get_abi_info: PLazAbiInfo; LAZ_CALL;
function laz_last_error_code: Int32; LAZ_CALL;
function laz_last_error_message: PChar; LAZ_CALL;
procedure laz_clear_error; LAZ_CALL;

implementation

const
  STR_RING_SLOTS = 32;

threadvar
  GStrRing: array[0..STR_RING_SLOTS - 1] of UTF8String;
  GStrRingIdx: Integer;
  GLastErrCode: Int32;
  GLastErrMsg: UTF8String;

var
  GAbiInfo: TLazAbiInfo;
  GVersionStr: array[0..15] of AnsiChar = 'lazcpp 1.2.0'#0;

function LazRetStr(const S: string): PChar;
var
  Slot: Integer;
begin
  Slot := GStrRingIdx and (STR_RING_SLOTS - 1);
  GStrRingIdx := (Slot + 1) and (STR_RING_SLOTS - 1);
  GStrRing[Slot] := UTF8String(S);
  if Length(GStrRing[Slot]) = 0 then
    Result := PChar('')
  else
    Result := PChar(GStrRing[Slot]);
end;

procedure LazClearError;
begin
  GLastErrCode := LAZ_OK;
  GLastErrMsg := '';
end;

procedure LazSetError(Code: Int32; const Msg: string);
begin
  GLastErrCode := Code;
  GLastErrMsg := UTF8String(Msg);
end;

function LazGetLastErrorCode: Int32;
begin
  Result := GLastErrCode;
end;

function LazGetLastErrorMsg: PChar;
begin
  if Length(GLastErrMsg) = 0 then
    Result := PChar('')
  else
    Result := PChar(GLastErrMsg);
end;

function laz_abi_version: UInt32; LAZ_CALL;
begin
  Result := LAZ_ABI_VER;
end;

function laz_get_abi_info: PLazAbiInfo; LAZ_CALL;
begin
  Result := @GAbiInfo;
end;

function laz_last_error_code: Int32; LAZ_CALL;
begin
  Result := LazGetLastErrorCode;
end;

function laz_last_error_message: PChar; LAZ_CALL;
begin
  Result := LazGetLastErrorMsg;
end;

procedure laz_clear_error; LAZ_CALL;
begin
  LazClearError;
end;

initialization
  GAbiInfo.StructSize := SizeOf(TLazAbiInfo);
  GAbiInfo.AbiVersion := LAZ_ABI_VER;
  GAbiInfo.PointerSize := SizeOf(Pointer);
  GAbiInfo.Flags := 1; // bit 0: native text .lfm support
  GAbiInfo.VersionStr := @GVersionStr[0];

end.
