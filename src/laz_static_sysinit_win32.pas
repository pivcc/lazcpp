unit laz_static_sysinit_win32;

{$mode objfpc}

interface

implementation

procedure asm_exit; stdcall;
begin
end;

var
  SysInstance: LongInt;
  TlsKeyVar: DWord = $ffffffff;

  InitFinalTable: record end; external name 'INITFINAL';
  ThreadvarTablesTable: record end; external name 'FPC_THREADVARTABLES';
  WideInitTables: record end; external name 'FPC_WIDEINITTABLES';
  ResStrInitTables: record end; external name 'FPC_RESSTRINITTABLES';
  ResourceStringTables: record end; external name 'FPC_RESOURCESTRINGTABLES';
  valgrind_used: Boolean; external name '__fpc_valgrind';

function DLL_Entry(constref info: TEntryInformation): LongBool; external name '_FPC_DLL_Entry';
procedure PascalMain; external name 'PASCALMAIN';

const
  SysInitEntryInformation: TEntryInformation = (
    InitFinalTable: @InitFinalTable;
    ThreadvarTablesTable: @ThreadvarTablesTable;
    ResourceStringTables: @ResourceStringTables;
    ResStrInitTables: @ResStrInitTables;
    ResLocation: nil;
    PascalMain: @PascalMain;
    valgrind_used: False;
    OS: (
      asm_exit: @asm_exit;
      TlsKeyAddr: @TlsKeyVar;
      SysInstance: @SysInstance;
      WideInitTables: @WideInitTables;
    );
  );

procedure LazFpcStaticDllMain(_hinstance: LongInt; _dllreason: DWord; _dllparam: Pointer);
  stdcall; public name '_laz_fpc_static_dllmain@12';
begin
  IsConsole := True;
  SysInstance := _hinstance;
  DllReason := _dllreason;
  DllParam := PtrInt(_dllparam);
  SysInitEntryInformation.valgrind_used := valgrind_used;
  DLL_Entry(SysInitEntryInformation);
end;

end.
