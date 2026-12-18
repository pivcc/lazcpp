unit laz_rtti;

{$mode objfpc}{$H+}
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

implementation

uses
  Controls, Forms, ExtCtrls, InterfaceBase
  {$IFDEF LCLGTK3}{$IFDEF LAZ_FEAT_EXT}, Spin{$ENDIF}{$ENDIF};

type
  TGraphicControlAccess = class(TGraphicControl);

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
    // Workaround for Lazarus 4.4 GTK3 TGtk3SpinEdit.CreateWidget casting
    // TCustomFloatSpinEdit to TCustomSpinEdit (Round(Increment) = 0 -> GTK3 segfault).
    if (Target is TCustomFloatSpinEdit) and SameText(string(Info^.Name), 'Increment') and
       (Abs(Value) < 1.0) then
      Value := 1.0;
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
begin
  Result := PChar('');
  LazClearError;
  if (Obj = nil) or (PropPath = nil) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_prop_get_str: null argument');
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
begin
  LazClearError;
  if (Obj = nil) and (PropPath <> nil) and (string(PropPath) = '__laz_teardown') then
  begin
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    // Tear down Qt5/Qt6 Application/Screen/WidgetSet before main() returns to exit(),
    // while QtCore/QtGui/QtDBus statics and TLS are still alive (glibc runs __run_exit_handlers before _dl_fini).
    try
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
