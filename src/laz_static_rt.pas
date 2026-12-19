unit laz_static_rt;

{$mode objfpc}{$H+}

interface

implementation

{$IFDEF DARWIN}
var
  GStaticAutoInited: LongInt = 0;

procedure FpcLibMain; cdecl; external name 'FPC_LIBMAIN';

procedure LazStaticInit; cdecl; public name '_laz_static_init';
begin
  if GStaticAutoInited = 0 then
  begin
    FpcLibMain;
    GStaticAutoInited := 1;
  end;
end;

function LazStaticWasAutoInited: LongInt; cdecl; public name '_laz_static_was_auto_inited';
begin
  Result := GStaticAutoInited;
end;

procedure LazStaticFini; cdecl; public name '_laz_static_fini';
begin
  // Darwin sysinit.o has no FPC_LIB_EXIT symbol; FPC_LIBMAIN registers teardown internally.
end;

initialization
  GStaticAutoInited := 1;
{$ENDIF}

end.
