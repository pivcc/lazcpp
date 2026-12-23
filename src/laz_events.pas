unit laz_events;

{$mode objfpc}{$H+}
{$I laz_abi.inc}
{$IFDEF LAZ_USE_GENERATED_FEATURES}{$I laz_active_features.inc}{$ELSE}{$I laz_features.inc}{$ENDIF}

interface

uses
  Classes, SysUtils, Types, TypInfo, Controls, Forms, ComCtrls
  {$IFDEF LAZ_STATIC_LIB}, laz_static_hooks
  {$ELSE}{$IFDEF LAZ_FEAT_GRIDS}, Grids{$ENDIF}{$ENDIF}, laz_types;

function laz_on_notify(Obj: TLazHandle; EventName: PChar; Cb: TLazNotifyCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_close(FormObj: TLazHandle; Cb: TLazCloseCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_close_query(FormObj: TLazHandle; Cb: TLazCloseQueryCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_key(CtrlObj: TLazHandle; EventName: PChar; Cb: TLazKeyCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_mouse(CtrlObj: TLazHandle; EventName: PChar; Cb: TLazMouseCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_mouse_wheel(CtrlObj: TLazHandle; Cb: TLazMouseWheelCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_select_cell(GridObj: TLazHandle; Cb: TLazSelectCellCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_draw_cell(GridObj: TLazHandle; Cb: TLazDrawCellCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_tree_change(TreeObj: TLazHandle; Cb: TLazTreeChangeCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_list_select(LvObj: TLazHandle; Cb: TLazListSelectCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_list_data(LvObj: TLazHandle; Cb: TLazListDataCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_on_drop_files(FormObj: TLazHandle; Cb: TLazDropFilesCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
function laz_watch_destroy(CompObj: TLazHandle; OnDestroyCb: TLazDtorCb;
  UserData: Pointer): Int32; LAZ_CALL;

implementation

uses
  laz_rtti;

type
  TControlWheelAccess = class(TControl);
  {$IFDEF LAZ_FEAT_GRIDS}{$IFNDEF LAZ_STATIC_LIB}
  TCustomDrawGridAccess = class(TCustomDrawGrid);
  {$ENDIF}{$ENDIF}
  TCustomTreeViewAccess = class(TCustomTreeView);
  TCustomListViewAccess = class(TCustomListView);

  PDispatchFrame = ^TDispatchFrame;
  TDispatchFrame = record
    Alive: Boolean;
    Prev: PDispatchFrame;
  end;

  // Lightweight event trampoline owned by the target component's lifecycle.
  // Automatically invokes the C++ destructor callback when replaced or when
  // the bound LCL component is destroyed.
  TLazEventSlot = class(TComponent)
  private
    FEventKey: string;
    FUserData: Pointer;
    FDtor: TLazDtorCb;
    FInCall: Integer;
    FDetached: Boolean;
    FActiveFrame: PDispatchFrame;
    FNotifyCb: TLazNotifyCb;
    FCloseCb: TLazCloseCb;
    FCloseQueryCb: TLazCloseQueryCb;
    FKeyCb: TLazKeyCb;
    FMouseCb: TLazMouseCb;
    FMouseWheelCb: TLazMouseWheelCb;
    FSelectCellCb: TLazSelectCellCb;
    FDrawCellCb: TLazDrawCellCb;
    FTreeChangeCb: TLazTreeChangeCb;
    FListSelectCb: TLazListSelectCb;
    FListDataCb: TLazListDataCb;
    FDropFilesCb: TLazDropFilesCb;
    procedure BeginDispatch(var Frame: TDispatchFrame); inline;
    procedure EndDispatch(const Frame: TDispatchFrame); inline;
  public
    constructor CreateSlot(AOwner: TComponent; const AKey: string;
      AUserData: Pointer; ADtor: TLazDtorCb);
    destructor Destroy; override;
    procedure DetachOrFree;
    property EventKey: string read FEventKey;

    procedure HandleNotify(Sender: TObject);
    procedure HandleClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure HandleCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure HandleKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure HandleMouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure HandleMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure HandleMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: Integer;
      MousePos: TPoint; var Handled: Boolean);
    procedure HandleSelectCell(Sender: TObject; aCol, aRow: Integer; var CanSelect: Boolean);
    {$IFDEF LAZ_FEAT_GRIDS}{$IFNDEF LAZ_STATIC_LIB}
    procedure HandleDrawCell(Sender: TObject; aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState);
    {$ENDIF}{$ENDIF}
    procedure HandleTreeChange(Sender: TObject; Node: TTreeNode);
    procedure HandleListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure HandleListData(Sender: TObject; Item: TListItem);
    procedure HandleDropFiles(Sender: TObject; const FileNames: array of string);
  end;

procedure SafeCallDtor(Dtor: TLazDtorCb; UserData: Pointer); inline;
begin
  if Assigned(Dtor) then
  begin
    try
      Dtor(UserData);
    except
      // Never propagate destructor errors across DLL boundary
    end;
  end;
end;

function ShiftStateToMask(Shift: TShiftState): UInt32; inline;
begin
  Result := 0;
  if ssShift in Shift then Result := Result or 1;
  if ssAlt in Shift then Result := Result or 2;
  if ssCtrl in Shift then Result := Result or 4;
  if ssLeft in Shift then Result := Result or 8;
  if ssRight in Shift then Result := Result or 16;
  if ssMiddle in Shift then Result := Result or 32;
  if ssDouble in Shift then Result := Result or 64;
end;

procedure RemoveExistingSlots(AOwner: TComponent; const AKey: string; KeepSlot: TLazEventSlot = nil);
var
  I: Integer;
  Comp: TComponent;
begin
  if (AOwner = nil) or (AKey = '') then Exit;
  for I := AOwner.ComponentCount - 1 downto 0 do
  begin
    Comp := AOwner.Components[I];
    if (Comp is TLazEventSlot) and (Comp <> KeepSlot) and
       (not TLazEventSlot(Comp).FDetached) and
       SameText(TLazEventSlot(Comp).EventKey, AKey) then
      TLazEventSlot(Comp).DetachOrFree;
  end;
end;

function IsNotifyEventProp(Info: PPropInfo): Boolean;
var
  TD: PTypeData;
begin
  Result := False;
  if (Info = nil) or (Info^.PropType = nil) or (Info^.PropType^.Kind <> tkMethod) then Exit;
  if SameText(string(Info^.PropType^.Name), 'TNotifyEvent') then Exit(True);
  TD := GetTypeData(Info^.PropType);
  Result := (TD <> nil) and (TD^.MethodKind = mkProcedure) and (TD^.ParamCount = 1);
end;

constructor TLazEventSlot.CreateSlot(AOwner: TComponent; const AKey: string;
  AUserData: Pointer; ADtor: TLazDtorCb);
begin
  inherited Create(AOwner);
  FEventKey := AKey;
  FUserData := AUserData;
  FDtor := ADtor;
  FInCall := 0;
  FDetached := False;
  FActiveFrame := nil;
end;

procedure TLazEventSlot.BeginDispatch(var Frame: TDispatchFrame);
begin
  Frame.Alive := True;
  Frame.Prev := FActiveFrame;
  FActiveFrame := @Frame;
  Inc(FInCall);
end;

procedure TLazEventSlot.EndDispatch(const Frame: TDispatchFrame);
begin
  if not Frame.Alive then Exit;
  FActiveFrame := Frame.Prev;
  Dec(FInCall);
  if FDetached and (FInCall <= 0) then
    Free;
end;

procedure TLazEventSlot.DetachOrFree;
begin
  FDetached := True;
  FNotifyCb := nil;
  FCloseCb := nil;
  FCloseQueryCb := nil;
  FKeyCb := nil;
  FMouseCb := nil;
  FMouseWheelCb := nil;
  FSelectCellCb := nil;
  FDrawCellCb := nil;
  FTreeChangeCb := nil;
  FListSelectCb := nil;
  FListDataCb := nil;
  FDropFilesCb := nil;
  if FInCall <= 0 then
    Free;
end;

destructor TLazEventSlot.Destroy;
var
  D: TLazDtorCb;
  U: Pointer;
  P: PDispatchFrame;
begin
  P := FActiveFrame;
  while P <> nil do
  begin
    P^.Alive := False;
    P := P^.Prev;
  end;
  FActiveFrame := nil;
  D := FDtor;
  U := FUserData;
  FDtor := nil;
  FUserData := nil;
  SafeCallDtor(D, U);
  inherited Destroy;
end;

procedure TLazEventSlot.HandleNotify(Sender: TObject);
var
  Cb: TLazNotifyCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FNotifyCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Cb(Sender, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleClose(Sender: TObject; var CloseAction: TCloseAction);
var
  Act: Int32;
  Cb: TLazCloseCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FCloseCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Act := Ord(CloseAction);
    Cb(Sender, @Act, U);
    if (Act >= Ord(Low(TCloseAction))) and (Act <= Ord(High(TCloseAction))) then
      CloseAction := TCloseAction(Act);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  Flag: Int32;
  Cb: TLazCloseQueryCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FCloseQueryCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if CanClose then Flag := 1 else Flag := 0;
    Cb(Sender, @Flag, U);
    CanClose := Flag <> 0;
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleKey(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Cb: TLazKeyCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FKeyCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Cb(Sender, @Key, ShiftStateToMask(Shift), U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleMouse(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Cb: TLazMouseCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FMouseCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Cb(Sender, Ord(Button), ShiftStateToMask(Shift), X, Y, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  Cb: TLazMouseCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FMouseCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Cb(Sender, -1, ShiftStateToMask(Shift), X, Y, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleMouseWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
var
  H: Int32;
  Cb: TLazMouseWheelCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FMouseWheelCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if Handled then H := 1 else H := 0;
    Cb(Sender, WheelDelta, ShiftStateToMask(Shift), MousePos.X, MousePos.Y, @H, U);
    Handled := H <> 0;
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleSelectCell(Sender: TObject; aCol, aRow: Integer;
  var CanSelect: Boolean);
var
  Flag: Int32;
  Cb: TLazSelectCellCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FSelectCellCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if CanSelect then Flag := 1 else Flag := 0;
    Cb(Sender, aCol, aRow, @Flag, U);
    CanSelect := Flag <> 0;
  finally
    EndDispatch(Frame);
  end;
end;

{$IFDEF LAZ_FEAT_GRIDS}{$IFNDEF LAZ_STATIC_LIB}
procedure TLazEventSlot.HandleDrawCell(Sender: TObject; aCol, aRow: Integer;
  aRect: TRect; aState: TGridDrawState);
var
  Mask: UInt32;
  Cv: TLazHandle;
  Cb: TLazDrawCellCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FDrawCellCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Mask := 0;
    if gdSelected in aState then Mask := Mask or 1;
    if gdFocused in aState then Mask := Mask or 2;
    if gdFixed in aState then Mask := Mask or 4;
    if gdHot in aState then Mask := Mask or 8;
    if (Sender <> nil) and (Sender is TCustomGrid) then
      Cv := TCustomGrid(Sender).Canvas
    else
      Cv := nil;
    Cb(Sender, Cv, aCol, aRow, aRect.Left, aRect.Top, aRect.Right, aRect.Bottom, Mask, U);
  finally
    EndDispatch(Frame);
  end;
end;
{$ENDIF}{$ENDIF}

procedure TLazEventSlot.HandleTreeChange(Sender: TObject; Node: TTreeNode);
var
  Cb: TLazTreeChangeCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FTreeChangeCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    Cb(Sender, Node, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  Sel: Int32;
  Cb: TLazListSelectCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FListSelectCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if Selected then Sel := 1 else Sel := 0;
    Cb(Sender, Item, Sel, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleListData(Sender: TObject; Item: TListItem);
var
  Idx: Int32;
  Cb: TLazListDataCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FListDataCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    if Item <> nil then Idx := Item.Index else Idx := -1;
    Cb(Sender, Item, Idx, U);
  finally
    EndDispatch(Frame);
  end;
end;

procedure TLazEventSlot.HandleDropFiles(Sender: TObject; const FileNames: array of string);
var
  Utf8List: array of UTF8String;
  Ptrs: array of PChar;
  I, N: Integer;
  Cb: TLazDropFilesCb;
  U: Pointer;
  Frame: TDispatchFrame;
begin
  Cb := FDropFilesCb;
  U := FUserData;
  if not Assigned(Cb) then Exit;
  BeginDispatch(Frame);
  try
    N := Length(FileNames);
    SetLength(Utf8List, N);
    SetLength(Ptrs, N);
    for I := 0 to N - 1 do
    begin
      Utf8List[I] := UTF8String(FileNames[I]);
      Ptrs[I] := PChar(Utf8List[I]);
    end;
    if N > 0 then
      Cb(Sender, @Ptrs[0], N, U)
    else
      Cb(Sender, nil, 0, U);
  finally
    EndDispatch(Frame);
  end;
end;

function BindMethodEvent(Obj: TLazHandle; const EventName: string;
  out Target: TObject; out Info: PPropInfo; out OwnerComp: TComponent): Int32;
begin
  LazClearError;
  Target := nil;
  Info := nil;
  OwnerComp := nil;
  if (Obj = nil) or (EventName = '') then
  begin
    LazSetError(LAZ_ERR_INVALID, 'BindMethodEvent: null argument');
    Exit(LAZ_ERR_INVALID);
  end;
  if not ResolvePropPath(TObject(Obj), EventName, Target, Info) then
  begin
    LazSetError(LAZ_ERR_NOT_FOUND, 'Event property not found: ' + EventName);
    Exit(LAZ_ERR_NOT_FOUND);
  end;
  if (Info^.PropType = nil) or (Info^.PropType^.Kind <> tkMethod) then
  begin
    LazSetError(LAZ_ERR_TYPE, 'Property is not an event: ' + EventName);
    Exit(LAZ_ERR_TYPE);
  end;
  if Info^.SetProc = nil then
  begin
    LazSetError(LAZ_ERR_TYPE, 'Event property is read-only: ' + EventName);
    Exit(LAZ_ERR_TYPE);
  end;
  if TObject(Obj) is TComponent then
    OwnerComp := TComponent(Obj)
  else if Target is TComponent then
    OwnerComp := TComponent(Target);
  if OwnerComp = nil then
  begin
    LazSetError(LAZ_ERR_INVALID, 'Event target must be owned by a TComponent: ' + EventName);
    Exit(LAZ_ERR_INVALID);
  end;
  Result := LAZ_OK;
end;

procedure ClearMethodProp(Target: TObject; Info: PPropInfo);
var
  EmptyM: TMethod;
begin
  EmptyM.Code := nil;
  EmptyM.Data := nil;
  SetMethodProp(Target, Info, EmptyM);
end;

function laz_on_notify(Obj: TLazHandle; EventName: PChar; Cb: TLazNotifyCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  OwnerComp: TComponent;
  Slot: TLazEventSlot;
  M: TMethod;
  Key: string;
begin
  LazClearError;
  if EventName = nil then
  begin
    SafeCallDtor(Dtor, UserData);
    LazSetError(LAZ_ERR_INVALID, 'laz_on_notify: EventName is null');
    Exit(LAZ_ERR_INVALID);
  end;
  Slot := nil;
  try
    Key := string(EventName);
    Result := BindMethodEvent(Obj, Key, Target, Info, OwnerComp);
    if Result <> LAZ_OK then
    begin
      SafeCallDtor(Dtor, UserData);
      Exit;
    end;
    if not Assigned(Cb) then
    begin
      ClearMethodProp(Target, Info);
      RemoveExistingSlots(OwnerComp, Key, nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    if not IsNotifyEventProp(Info) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_TYPE, 'Event is not TNotifyEvent-compatible: ' + Key + ' (' + string(Info^.PropType^.Name) + ')');
      Exit(LAZ_ERR_TYPE);
    end;
    Slot := TLazEventSlot.CreateSlot(OwnerComp, Key, nil, nil);
    Slot.FNotifyCb := Cb;
    M.Code := @TLazEventSlot.HandleNotify;
    M.Data := Slot;
    SetMethodProp(Target, Info, M);
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(OwnerComp, Key, Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_close(FormObj: TLazHandle; Cb: TLazCloseCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  F: TCustomForm;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (FormObj = nil) or not (TObject(FormObj) is TCustomForm) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_close: expected TCustomForm');
      Exit(LAZ_ERR_INVALID);
    end;
    F := TCustomForm(FormObj);
    if not Assigned(Cb) then
    begin
      F.OnClose := nil;
      RemoveExistingSlots(F, 'OnClose', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(F, 'OnClose', nil, nil);
    Slot.FCloseCb := Cb;
    F.OnClose := @Slot.HandleClose;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(F, 'OnClose', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_close_query(FormObj: TLazHandle; Cb: TLazCloseQueryCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  F: TCustomForm;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (FormObj = nil) or not (TObject(FormObj) is TCustomForm) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_close_query: expected TCustomForm');
      Exit(LAZ_ERR_INVALID);
    end;
    F := TCustomForm(FormObj);
    if not Assigned(Cb) then
    begin
      F.OnCloseQuery := nil;
      RemoveExistingSlots(F, 'OnCloseQuery', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(F, 'OnCloseQuery', nil, nil);
    Slot.FCloseQueryCb := Cb;
    F.OnCloseQuery := @Slot.HandleCloseQuery;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(F, 'OnCloseQuery', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_key(CtrlObj: TLazHandle; EventName: PChar; Cb: TLazKeyCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  OwnerComp: TComponent;
  Slot: TLazEventSlot;
  M: TMethod;
  Key: string;
begin
  LazClearError;
  if EventName = nil then
  begin
    SafeCallDtor(Dtor, UserData);
    LazSetError(LAZ_ERR_INVALID, 'laz_on_key: EventName is null');
    Exit(LAZ_ERR_INVALID);
  end;
  Slot := nil;
  try
    Key := string(EventName);
    Result := BindMethodEvent(CtrlObj, Key, Target, Info, OwnerComp);
    if Result <> LAZ_OK then
    begin
      SafeCallDtor(Dtor, UserData);
      Exit;
    end;
    if not SameText(string(Info^.PropType^.Name), 'TKeyEvent') then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_TYPE, 'Event is not TKeyEvent: ' + Key + ' (' + string(Info^.PropType^.Name) + ')');
      Exit(LAZ_ERR_TYPE);
    end;
    if not Assigned(Cb) then
    begin
      ClearMethodProp(Target, Info);
      RemoveExistingSlots(OwnerComp, Key, nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(OwnerComp, Key, nil, nil);
    Slot.FKeyCb := Cb;
    M.Code := @TLazEventSlot.HandleKey;
    M.Data := Slot;
    SetMethodProp(Target, Info, M);
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(OwnerComp, Key, Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_mouse(CtrlObj: TLazHandle; EventName: PChar; Cb: TLazMouseCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  Target: TObject;
  Info: PPropInfo;
  OwnerComp: TComponent;
  Slot: TLazEventSlot;
  M: TMethod;
  Key, TypeName: string;
  IsMoveEvent: Boolean;
begin
  LazClearError;
  if EventName = nil then
  begin
    SafeCallDtor(Dtor, UserData);
    LazSetError(LAZ_ERR_INVALID, 'laz_on_mouse: EventName is null');
    Exit(LAZ_ERR_INVALID);
  end;
  Slot := nil;
  try
    Key := string(EventName);
    Result := BindMethodEvent(CtrlObj, Key, Target, Info, OwnerComp);
    if Result <> LAZ_OK then
    begin
      SafeCallDtor(Dtor, UserData);
      Exit;
    end;
    TypeName := string(Info^.PropType^.Name);
    if SameText(TypeName, 'TMouseEvent') then
      IsMoveEvent := False
    else if SameText(TypeName, 'TMouseMoveEvent') then
      IsMoveEvent := True
    else
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_TYPE, 'Event is not TMouseEvent or TMouseMoveEvent: ' + Key + ' (' + TypeName + ')');
      Exit(LAZ_ERR_TYPE);
    end;
    if not Assigned(Cb) then
    begin
      ClearMethodProp(Target, Info);
      RemoveExistingSlots(OwnerComp, Key, nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(OwnerComp, Key, nil, nil);
    Slot.FMouseCb := Cb;
    if IsMoveEvent then
      M.Code := @TLazEventSlot.HandleMouseMove
    else
      M.Code := @TLazEventSlot.HandleMouse;
    M.Data := Slot;
    SetMethodProp(Target, Info, M);
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(OwnerComp, Key, Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_select_cell(GridObj: TLazHandle; Cb: TLazSelectCellCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  LazClearError;
  if Assigned(GLazStaticOnSelectCell) then
    Result := GLazStaticOnSelectCell(GridObj, Cb, UserData, Dtor)
  else
  begin
    SafeCallDtor(Dtor, UserData);
    LazSetError(LAZ_ERR_NOT_FOUND, 'Grids static stub not registered');
    Result := LAZ_ERR_NOT_FOUND;
  end;
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomDrawGridAccess;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (GridObj = nil) or not (TObject(GridObj) is TCustomDrawGrid) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_select_cell: expected TCustomDrawGrid');
      Exit(LAZ_ERR_INVALID);
    end;
    G := TCustomDrawGridAccess(GridObj);
    if not Assigned(Cb) then
    begin
      G.OnSelectCell := nil;
      RemoveExistingSlots(G, 'OnSelectCell', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(G, 'OnSelectCell', nil, nil);
    Slot.FSelectCellCb := Cb;
    G.OnSelectCell := @Slot.HandleSelectCell;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(G, 'OnSelectCell', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;
{$ELSE}
begin
  SafeCallDtor(Dtor, UserData);
  LazSetError(LAZ_ERR_NOT_FOUND, 'LAZ_FEAT_GRIDS is disabled in this build');
  Result := LAZ_ERR_NOT_FOUND;
end;
{$ENDIF}

function laz_on_tree_change(TreeObj: TLazHandle; Cb: TLazTreeChangeCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  TV: TCustomTreeViewAccess;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (TreeObj = nil) or not (TObject(TreeObj) is TCustomTreeView) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_tree_change: expected TCustomTreeView');
      Exit(LAZ_ERR_INVALID);
    end;
    TV := TCustomTreeViewAccess(TreeObj);
    if not Assigned(Cb) then
    begin
      TV.OnChange := nil;
      RemoveExistingSlots(TV, 'OnChange', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(TV, 'OnChange', nil, nil);
    Slot.FTreeChangeCb := Cb;
    TV.OnChange := @Slot.HandleTreeChange;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(TV, 'OnChange', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_list_select(LvObj: TLazHandle; Cb: TLazListSelectCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  LV: TCustomListViewAccess;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (LvObj = nil) or not (TObject(LvObj) is TCustomListView) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_list_select: expected TCustomListView');
      Exit(LAZ_ERR_INVALID);
    end;
    LV := TCustomListViewAccess(LvObj);
    if not Assigned(Cb) then
    begin
      LV.OnSelectItem := nil;
      RemoveExistingSlots(LV, 'OnSelectItem', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(LV, 'OnSelectItem', nil, nil);
    Slot.FListSelectCb := Cb;
    LV.OnSelectItem := @Slot.HandleListSelect;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(LV, 'OnSelectItem', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_drop_files(FormObj: TLazHandle; Cb: TLazDropFilesCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  F: TCustomForm;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (FormObj = nil) or not (TObject(FormObj) is TCustomForm) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_drop_files: expected TCustomForm');
      Exit(LAZ_ERR_INVALID);
    end;
    F := TCustomForm(FormObj);
    if not Assigned(Cb) then
    begin
      F.OnDropFiles := nil;
      RemoveExistingSlots(F, 'OnDropFiles', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(F, 'OnDropFiles', nil, nil);
    Slot.FDropFilesCb := Cb;
    F.OnDropFiles := @Slot.HandleDropFiles;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(F, 'OnDropFiles', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_mouse_wheel(CtrlObj: TLazHandle; Cb: TLazMouseWheelCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  C: TControl;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (CtrlObj = nil) or not (TObject(CtrlObj) is TControl) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_mouse_wheel: expected TControl');
      Exit(LAZ_ERR_INVALID);
    end;
    C := TControl(CtrlObj);
    if not Assigned(Cb) then
    begin
      TControlWheelAccess(C).OnMouseWheel := nil;
      RemoveExistingSlots(C, 'OnMouseWheel', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(C, 'OnMouseWheel', nil, nil);
    Slot.FMouseWheelCb := Cb;
    TControlWheelAccess(C).OnMouseWheel := @Slot.HandleMouseWheel;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(C, 'OnMouseWheel', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_on_draw_cell(GridObj: TLazHandle; Cb: TLazDrawCellCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  LazClearError;
  if Assigned(GLazStaticOnDrawCell) then
    Result := GLazStaticOnDrawCell(GridObj, Cb, UserData, Dtor)
  else
  begin
    SafeCallDtor(Dtor, UserData);
    LazSetError(LAZ_ERR_NOT_FOUND, 'Grids static stub not registered');
    Result := LAZ_ERR_NOT_FOUND;
  end;
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomDrawGridAccess;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (GridObj = nil) or not (TObject(GridObj) is TCustomDrawGrid) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_draw_cell: expected TCustomDrawGrid');
      Exit(LAZ_ERR_INVALID);
    end;
    G := TCustomDrawGridAccess(GridObj);
    if not Assigned(Cb) then
    begin
      G.OnDrawCell := nil;
      RemoveExistingSlots(G, 'OnDrawCell', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(G, 'OnDrawCell', nil, nil);
    Slot.FDrawCellCb := Cb;
    G.OnDrawCell := @Slot.HandleDrawCell;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(G, 'OnDrawCell', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;
{$ELSE}
begin
  SafeCallDtor(Dtor, UserData);
  LazSetError(LAZ_ERR_NOT_FOUND, 'LAZ_FEAT_GRIDS is disabled in this build');
  Result := LAZ_ERR_NOT_FOUND;
end;
{$ENDIF}

function laz_on_list_data(LvObj: TLazHandle; Cb: TLazListDataCb;
  UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  LV: TCustomListViewAccess;
  Slot: TLazEventSlot;
begin
  LazClearError;
  Slot := nil;
  try
    if (LvObj = nil) or not (TObject(LvObj) is TCustomListView) then
    begin
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_INVALID, 'laz_on_list_data: expected TCustomListView');
      Exit(LAZ_ERR_INVALID);
    end;
    LV := TCustomListViewAccess(LvObj);
    if not Assigned(Cb) then
    begin
      LV.OnData := nil;
      RemoveExistingSlots(LV, 'OnData', nil);
      SafeCallDtor(Dtor, UserData);
      Exit(LAZ_OK);
    end;
    Slot := TLazEventSlot.CreateSlot(LV, 'OnData', nil, nil);
    Slot.FListDataCb := Cb;
    LV.OnData := @Slot.HandleListData;
    Slot.FUserData := UserData;
    Slot.FDtor := Dtor;
    RemoveExistingSlots(LV, 'OnData', Slot);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      if Slot <> nil then
        Slot.Free;
      SafeCallDtor(Dtor, UserData);
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_watch_destroy(CompObj: TLazHandle; OnDestroyCb: TLazDtorCb;
  UserData: Pointer): Int32; LAZ_CALL;
begin
  LazClearError;
  try
    if (CompObj = nil) or (not Assigned(OnDestroyCb)) or not (TObject(CompObj) is TComponent) then
    begin
      LazSetError(LAZ_ERR_INVALID, 'laz_watch_destroy: expected TComponent and valid callback');
      Exit(LAZ_ERR_INVALID);
    end;
    // Empty EventKey so RemoveExistingSlots never touches destroy watchers.
    TLazEventSlot.CreateSlot(TComponent(CompObj), '', UserData, OnDestroyCb);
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
