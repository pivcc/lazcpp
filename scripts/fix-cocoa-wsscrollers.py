#!/usr/bin/env python3
"""Patch Lazarus 4.4 lcl/interfaces/cocoa/cocoawsscrollers.pas for LAB-21.

Upstream Lazarus 4.4's global singleton TASyncLCLControlAdjustSizer stores a raw
TWinControl pointer (_control) and queues @doAdjustSize against the singleton
itself instead of the target control. If the target control or its parent form
is freed before the next Application.ProcessMessages tick, RemoveAsyncCalls(target)
cannot cancel the pending callback and doAdjustSize dereferences freed memory
(EXC_BAD_ACCESS pc=0x0 in cocoawsscrollers.pas:141).

This script modifies ONLY the `implementation` section (keeping `interface`
byte-for-byte identical so all precompiled LCL .ppu interface CRCs remain valid),
attaching a TComponent FreeNotification watcher and clearing _control/_doing
before invoking Ctrl.AdjustSize. If a future Lazarus release has already changed
that block, it prints a note and exits 0 without touching anything.
"""

import pathlib
import sys

OLD_BLOCK = """{ TASyncLCLControlAdjustSizer }

procedure TASyncLCLControlAdjustSizer.doAdjustSize(data: PtrInt);
begin
  _control.AdjustSize;
  _doing:= False;
end;

procedure TASyncLCLControlAdjustSizer.adjustSize(control: TWinControl);
begin
  _control:= control;
  _control.InvalidateClientRectCache(true);
  if NOT _doing then
    Application.QueueAsyncCall(@doAdjustSize, 0);
  _doing:= True;
end;

initialization
  ASyncLCLControlAdjustSizer:= TASyncLCLControlAdjustSizer.Create;

finalization
  FreeAndNil( ASyncLCLControlAdjustSizer );"""

NEW_BLOCK = """{ TASyncLCLControlAdjustSizer — LAB-21 FreeNotification guard }

type
  TControlFreeWatcher = class(TComponent)
  private
    FOwnerSizer: TASyncLCLControlAdjustSizer;
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  end;

var
  GControlFreeWatcher: TControlFreeWatcher = nil;

procedure TControlFreeWatcher.Notification(AComponent: TComponent; Operation: TOperation);
begin
  if (Operation = opRemove) and Assigned(FOwnerSizer) and (AComponent = FOwnerSizer._control) then
  begin
    FOwnerSizer._control := nil;
    if FOwnerSizer._doing then
    begin
      FOwnerSizer._doing := False;
      if Assigned(Application) and not (AppDoNotCallAsyncQueue in Application.Flags) then
        Application.RemoveAsyncCalls(FOwnerSizer);
    end;
  end;
  inherited Notification(AComponent, Operation);
end;

procedure TASyncLCLControlAdjustSizer.doAdjustSize(data: PtrInt);
var
  Ctrl: TWinControl;
begin
  Ctrl := _control;
  _control := nil;
  _doing := False;
  if Ctrl = nil then
    Exit;
  if Assigned(GControlFreeWatcher) then
    Ctrl.RemoveFreeNotification(GControlFreeWatcher);
  if csDestroying in Ctrl.ComponentState then
    Exit;
  Ctrl.AdjustSize;
end;

procedure TASyncLCLControlAdjustSizer.adjustSize(control: TWinControl);
begin
  if (control = nil) or (csDestroying in control.ComponentState) then
    Exit;
  if Assigned(_control) and (_control <> control) and Assigned(GControlFreeWatcher) then
    _control.RemoveFreeNotification(GControlFreeWatcher);
  _control := control;
  if Assigned(GControlFreeWatcher) then
    _control.FreeNotification(GControlFreeWatcher);
  _control.InvalidateClientRectCache(true);
  if (NOT _doing) and Assigned(Application) and not (AppDoNotCallAsyncQueue in Application.Flags) then
  begin
    _doing := True;
    try
      Application.QueueAsyncCall(@doAdjustSize, 0);
    except
      _doing := False;
      raise;
    end;
  end;
end;

initialization
  ASyncLCLControlAdjustSizer := TASyncLCLControlAdjustSizer.Create;
  GControlFreeWatcher := TControlFreeWatcher.Create(nil);
  GControlFreeWatcher.FOwnerSizer := ASyncLCLControlAdjustSizer;

finalization
  if Assigned(ASyncLCLControlAdjustSizer) then
  begin
    if Assigned(ASyncLCLControlAdjustSizer._control) and Assigned(GControlFreeWatcher) then
      ASyncLCLControlAdjustSizer._control.RemoveFreeNotification(GControlFreeWatcher);
    ASyncLCLControlAdjustSizer._control := nil;
    ASyncLCLControlAdjustSizer._doing := False;
    if Assigned(Application) and not (AppDoNotCallAsyncQueue in Application.Flags) then
      Application.RemoveAsyncCalls(ASyncLCLControlAdjustSizer);
  end;
  if Assigned(GControlFreeWatcher) then
    GControlFreeWatcher.FOwnerSizer := nil;
  FreeAndNil(GControlFreeWatcher);
  FreeAndNil(ASyncLCLControlAdjustSizer);"""


def main() -> int:
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <src_cocoawsscrollers.pas> <dst_cocoawsscrollers.pas>", file=sys.stderr)
        return 2

    src = pathlib.Path(sys.argv[1])
    dst = pathlib.Path(sys.argv[2])
    if not src.is_file():
        print(f"SKIP: {src} not found", file=sys.stderr)
        return 10

    raw = src.read_text(encoding="utf-8")
    eol = "\r\n" if "\r\n" in raw else "\n"
    norm = raw.replace("\r\n", "\n")

    if "TControlFreeWatcher" in norm:
        print("OK: cocoawsscrollers.pas already contains LAB-21 FreeNotification guard")
        dst.parent.mkdir(parents=True, exist_ok=True)
        with dst.open("w", encoding="utf-8", newline="") as f:
            f.write(raw)
        return 0

    if OLD_BLOCK not in norm:
        print("SKIP: cocoawsscrollers.pas does not match unpatched Lazarus 4.4 block (assuming upstream fix)")
        return 10

    patched = norm.replace(OLD_BLOCK, NEW_BLOCK, 1)
    if eol != "\n":
        patched = patched.replace("\n", eol)

    # Sanity check: interface section must remain byte-for-byte identical.
    marker = "\nimplementation\n"
    if marker not in norm or norm.split(marker, 1)[0] != patched.split(marker, 1)[0]:
        print("FAIL: patch unexpectedly modified interface section", file=sys.stderr)
        return 1

    dst.parent.mkdir(parents=True, exist_ok=True)
    with dst.open("w", encoding="utf-8", newline="") as f:
        f.write(patched)
    print(f"OK: patched LAB-21 guard -> {dst}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
