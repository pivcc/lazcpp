unit laz_ops;

{$mode objfpc}{$H+}
{$IFDEF LCLCocoa}{$modeswitch objectivec1}{$ENDIF}
{$I laz_abi.inc}
{$IFDEF LAZ_USE_GENERATED_FEATURES}{$I laz_active_features.inc}{$ELSE}{$I laz_features.inc}{$ENDIF}

interface

uses
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}ctypes,{$ENDIF}
  {$IFDEF LCLQT5}qt5, qtobjects,{$ENDIF}
  {$IFDEF LCLQT6}qt6, qtobjects,{$ENDIF}
  {$IFDEF LCLCocoa}CocoaAll,{$ENDIF}
  {$IFDEF LCLGTK3}LazGdk3,{$ENDIF}
  Classes, SysUtils, Types, SyncObjs, DateUtils, Clipbrd, Graphics, GraphType, Controls, Forms,
  ExtCtrls, ComCtrls, Dialogs, Menus
  {$IFDEF LAZ_STATIC_LIB}, laz_static_hooks
  {$ELSE}
  {$IFDEF LAZ_FEAT_GRIDS}, Grids, ValEdit{$ENDIF}
  {$IFDEF LAZ_FEAT_DATETIME}, DateTimePicker{$ENDIF}
  {$ENDIF},
  InterfaceBase, LCLProc, LCLType, laz_types;

const
  LAZ_MAX_CONTROL_DIM      = 100000;
  LAZ_MAX_CONTROL_COORD    = 100000;
  LAZ_MAX_CONTROL_PIXELS   = Int64(67108864); // 64 MP (blocks 16384x65535 4 GiB Qt QPixmap OOM)
  LAZ_MAX_FONT_SIZE        = 1024;
  LAZ_MAX_FONT_HEIGHT      = 1024;
  LAZ_MAX_IMAGE_FILE_BYTES = Int64(128) * 1024 * 1024;
  LAZ_MAX_IMAGE_DIM        = 16384;
  LAZ_MAX_IMAGE_PIXELS     = Int64(64) * 1024 * 1024;

function LazCheckControlBounds(Left, Top, Width, Height: Int64; out ErrMsg: string): Boolean;
function LazValidateBMPRLEStream(S: TStream; PixelOffset: Int64; ReadSize: Int64;
  Height: Int64; IsRLE4: Boolean; out ErrMsg: string): Boolean;
function LazValidateDIBStream(S: TStream; StartPos, StreamEnd: Int64;
  IsIcon: Boolean; out ErrMsg: string): Boolean;
function LazValidateIconStream(S: TStream; out ErrMsg: string): Boolean;
function LazValidateIcnsStream(S: TStream; out ErrMsg: string): Boolean;
function LazValidateTiffStream(S: TStream; StartOff, FileSize: Int64; out ErrMsg: string): Boolean;
function LazValidateXpmStream(S: TStream; StartOff, FileSize: Int64; out ErrMsg: string): Boolean;
function LazValidateImageStream(S: TStream; out ErrMsg: string): Boolean;

// Application & UI thread dispatch
procedure laz_app_init; LAZ_CALL;
procedure laz_app_run; LAZ_CALL;
procedure laz_app_terminate; LAZ_CALL;
procedure laz_app_process_messages; LAZ_CALL;
procedure laz_app_set_title(Title: PChar); LAZ_CALL;
function laz_app_get_title: PChar; LAZ_CALL;
function laz_app_create_form: TLazHandle; LAZ_CALL;
function laz_app_main_form: TLazHandle; LAZ_CALL;
function laz_is_ui_thread: Int32; LAZ_CALL;
function laz_run_on_ui(TaskCb: TLazUiTaskCb; UserData: Pointer): Int32; LAZ_CALL;
function laz_post_to_ui(TaskCb: TLazUiTaskCb; UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;

// Dialogs & Clipboard
procedure laz_show_message(Msg: PChar); LAZ_CALL;
function laz_message_dlg(Msg: PChar; DlgType: Int32; ButtonsMask: UInt32): Int32; LAZ_CALL;
function laz_dialog_execute(DlgObj: TLazHandle): Int32; LAZ_CALL;
function laz_clipboard_get_text: PChar; LAZ_CALL;
procedure laz_clipboard_set_text(Text: PChar); LAZ_CALL;

// Object, Component, Control, WinControl, Form
function laz_class_name(Obj: TLazHandle): PChar; LAZ_CALL;
function laz_inherits_from(Obj: TLazHandle; ClassName: PChar): Int32; LAZ_CALL;
function laz_find_component(Root: TLazHandle; Name: PChar): TLazHandle; LAZ_CALL;
function laz_component_count(Root: TLazHandle): Int32; LAZ_CALL;
function laz_component_at(Root: TLazHandle; Index: Int32): TLazHandle; LAZ_CALL;
procedure laz_set_parent(Ctrl, Parent: TLazHandle); LAZ_CALL;
function laz_get_parent(Ctrl: TLazHandle): TLazHandle; LAZ_CALL;
procedure laz_set_bounds(Ctrl: TLazHandle; Left, Top, Width, Height: Int32); LAZ_CALL;
procedure laz_get_bounds(Ctrl: TLazHandle; Left, Top, Width, Height: PInt32); LAZ_CALL;
procedure laz_get_client_size(Ctrl: TLazHandle; Width, Height: PInt32); LAZ_CALL;
procedure laz_set_client_size(Ctrl: TLazHandle; Width, Height: Int32); LAZ_CALL;
function laz_get_hwnd(WinCtrl: TLazHandle): PtrUInt; LAZ_CALL;
procedure laz_show(Ctrl: TLazHandle); LAZ_CALL;
procedure laz_hide(Ctrl: TLazHandle); LAZ_CALL;
procedure laz_focus(WinCtrl: TLazHandle); LAZ_CALL;
function laz_focused(WinCtrl: TLazHandle): Int32; LAZ_CALL;
procedure laz_invalidate(Ctrl: TLazHandle); LAZ_CALL;
procedure laz_repaint(Ctrl: TLazHandle); LAZ_CALL;
procedure laz_bring_to_front(Ctrl: TLazHandle); LAZ_CALL;
procedure laz_send_to_back(Ctrl: TLazHandle); LAZ_CALL;
function laz_control_count(WinCtrl: TLazHandle): Int32; LAZ_CALL;
function laz_control_at(WinCtrl: TLazHandle; Index: Int32): TLazHandle; LAZ_CALL;
function laz_form_show_modal(FormObj: TLazHandle): Int32; LAZ_CALL;
procedure laz_form_close(FormObj: TLazHandle); LAZ_CALL;
procedure laz_button_click(BtnObj: TLazHandle); LAZ_CALL;

// TStrings operations
function laz_strings_count(Strs: TLazHandle): Int32; LAZ_CALL;
function laz_strings_get(Strs: TLazHandle; Index: Int32): PChar; LAZ_CALL;
procedure laz_strings_set(Strs: TLazHandle; Index: Int32; Value: PChar); LAZ_CALL;
function laz_strings_add(Strs: TLazHandle; Value: PChar): Int32; LAZ_CALL;
procedure laz_strings_insert(Strs: TLazHandle; Index: Int32; Value: PChar); LAZ_CALL;
procedure laz_strings_delete(Strs: TLazHandle; Index: Int32); LAZ_CALL;
procedure laz_strings_clear(Strs: TLazHandle); LAZ_CALL;
function laz_strings_index_of(Strs: TLazHandle; Value: PChar): Int32; LAZ_CALL;
function laz_strings_get_text(Strs: TLazHandle): PChar; LAZ_CALL;
procedure laz_strings_set_text(Strs: TLazHandle; Value: PChar); LAZ_CALL;

// StringGrid & ValueListEditor
function laz_grid_get_cell(Grid: TLazHandle; Col, Row: Int32): PChar; LAZ_CALL;
procedure laz_grid_set_cell(Grid: TLazHandle; Col, Row: Int32; Value: PChar); LAZ_CALL;
procedure laz_grid_set_col_width(Grid: TLazHandle; Col, WidthPx: Int32); LAZ_CALL;
procedure laz_grid_set_row_height(Grid: TLazHandle; Row, HeightPx: Int32); LAZ_CALL;
procedure laz_grid_clear(Grid: TLazHandle); LAZ_CALL;
procedure laz_vle_set_value(Vle: TLazHandle; Key, Value: PChar); LAZ_CALL;
function laz_vle_get_value(Vle: TLazHandle; Key: PChar): PChar; LAZ_CALL;

// TreeView
function laz_tree_add_root(Tree: TLazHandle; Text: PChar): TLazHandle; LAZ_CALL;
function laz_tree_add_child(Tree, ParentNode: TLazHandle; Text: PChar): TLazHandle; LAZ_CALL;
function laz_tree_node_get_text(Node: TLazHandle): PChar; LAZ_CALL;
procedure laz_tree_node_set_text(Node: TLazHandle; Text: PChar); LAZ_CALL;
procedure laz_tree_node_expand(Node: TLazHandle; Recurse: Int32); LAZ_CALL;
procedure laz_tree_node_collapse(Node: TLazHandle; Recurse: Int32); LAZ_CALL;
procedure laz_tree_node_delete(Node: TLazHandle); LAZ_CALL;
function laz_tree_count(Tree: TLazHandle): Int32; LAZ_CALL;
procedure laz_tree_clear(Tree: TLazHandle); LAZ_CALL;
function laz_tree_selected(Tree: TLazHandle): TLazHandle; LAZ_CALL;
procedure laz_tree_set_selected(Tree, Node: TLazHandle); LAZ_CALL;
procedure laz_tree_full_expand(Tree: TLazHandle); LAZ_CALL;
procedure laz_tree_full_collapse(Tree: TLazHandle); LAZ_CALL;

// ListView
function laz_lv_add_column(Lv: TLazHandle; Caption: PChar; WidthPx: Int32): TLazHandle; LAZ_CALL;
function laz_lv_add_item(Lv: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
function laz_lv_item_get_caption(Item: TLazHandle): PChar; LAZ_CALL;
procedure laz_lv_item_set_caption(Item: TLazHandle; Caption: PChar); LAZ_CALL;
procedure laz_lv_item_add_sub(Item: TLazHandle; SubText: PChar); LAZ_CALL;
function laz_lv_item_get_sub(Item: TLazHandle; Index: Int32): PChar; LAZ_CALL;
function laz_lv_item_get_checked(Item: TLazHandle): Int32; LAZ_CALL;
procedure laz_lv_item_set_checked(Item: TLazHandle; Checked: Int32); LAZ_CALL;
function laz_lv_count(Lv: TLazHandle): Int32; LAZ_CALL;
function laz_lv_selected(Lv: TLazHandle): TLazHandle; LAZ_CALL;
procedure laz_lv_clear(Lv: TLazHandle); LAZ_CALL;

// PageControl, Menus, ToolBar, StatusBar
function laz_pc_add_tab(Pc: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
function laz_pc_page_count(Pc: TLazHandle): Int32; LAZ_CALL;
function laz_pc_get_active_index(Pc: TLazHandle): Int32; LAZ_CALL;
procedure laz_pc_set_active_index(Pc: TLazHandle; Index: Int32); LAZ_CALL;
function laz_menu_add_item(MenuOrItem: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
procedure laz_menu_set_shortcut(Item: TLazHandle; ShortCutText: PChar); LAZ_CALL;
procedure laz_menu_clear(MenuOrItem: TLazHandle); LAZ_CALL;
procedure laz_menu_popup(PopupMenu: TLazHandle; X, Y: Int32); LAZ_CALL;
function laz_toolbar_add_button(Bar: TLazHandle; Caption: PChar; Style: Int32): TLazHandle; LAZ_CALL;
function laz_statusbar_add_panel(Bar: TLazHandle; Text: PChar; WidthPx: Int32): TLazHandle; LAZ_CALL;

// Canvas, Image, DateTimePicker, TrayIcon
procedure laz_canvas_move_to(CanvasObj: TLazHandle; X, Y: Int32); LAZ_CALL;
procedure laz_canvas_line_to(CanvasObj: TLazHandle; X, Y: Int32); LAZ_CALL;
procedure laz_canvas_rectangle(CanvasObj: TLazHandle; X1, Y1, X2, Y2: Int32); LAZ_CALL;
procedure laz_canvas_ellipse(CanvasObj: TLazHandle; X1, Y1, X2, Y2: Int32); LAZ_CALL;
procedure laz_canvas_text_out(CanvasObj: TLazHandle; X, Y: Int32; Text: PChar); LAZ_CALL;
procedure laz_canvas_set_pen(CanvasObj: TLazHandle; Color: UInt32; Width, Style: Int32); LAZ_CALL;
procedure laz_canvas_set_brush(CanvasObj: TLazHandle; Color: UInt32; Style: Int32); LAZ_CALL;
procedure laz_canvas_set_font(CanvasObj: TLazHandle; Name: PChar; Size: Int32; Color: UInt32; Bold: Int32); LAZ_CALL;
procedure laz_canvas_polyline(CanvasObj: TLazHandle; XyPairs: PInt32; PointCount, Closed: Int32); LAZ_CALL;
function laz_canvas_blit_rgba(CanvasObj: TLazHandle; X, Y, Width, Height: Int32;
  Rgba: PByte; StrideBytes: Int32): Int32; LAZ_CALL;
function laz_image_load_file(ImgObj: TLazHandle; FilePath: PChar): Int32; LAZ_CALL;
function laz_dtp_get_unix(DtpObj: TLazHandle): Int64; LAZ_CALL;
procedure laz_dtp_set_unix(DtpObj: TLazHandle; UnixTime: Int64); LAZ_CALL;
procedure laz_tray_show_balloon(TrayObj: TLazHandle); LAZ_CALL;

// Internal lifecycle helper (not part of C ABI): cancels pending worker-thread laz_run_on_ui waiters
procedure LazCancelPendingSyncTasks(CloseDispatcher: Boolean);

implementation

{$IF DEFINED(LCLGTK3) OR DEFINED(MSWINDOWS)}
uses
  {$IFDEF LCLGTK3}laz_rtti{$ENDIF}
  {$IF DEFINED(LCLGTK3) AND DEFINED(MSWINDOWS)},{$ENDIF}
  {$IFDEF MSWINDOWS}Themes{$ENDIF};
{$ENDIF}

{$IFDEF UNIX}
const
  {$IFDEF DARWIN}
  LAZ_LC_NUMERIC = 4; // macOS <locale.h> LC_NUMERIC
  {$ELSE}
  LAZ_LC_NUMERIC = 1; // Linux glibc <locale.h> LC_NUMERIC
  {$ENDIF}

function laz_c_setlocale(Category: cint; Locale: PAnsiChar): PAnsiChar; cdecl; external 'c' name 'setlocale';

procedure LazRestoreNumericLocale;
begin
  // LAB-10: Keep host C/C++ LC_NUMERIC at "C" so loading liblazcpp or initializing
  // Cocoa/GTK/Qt never silently flips snprintf("%.2f", 3.14) to "3,14".
  try
    laz_c_setlocale(LAZ_LC_NUMERIC, 'C');
  except
  end;
end;
{$ENDIF}

type
  TControlAccess = class(TControl);
  {$IFDEF LAZ_FEAT_GRIDS}{$IFNDEF LAZ_STATIC_LIB}
  TCustomGridAccess = class(TCustomGrid);
  {$ENDIF}{$ENDIF}
  TCustomListViewAccess = class(TCustomListView);

  PLazAsyncTask = ^TLazAsyncTask;
  TLazAsyncTask = record
    Cb: TLazUiTaskCb;
    UserData: Pointer;
    Dtor: TLazDtorCb;
  end;

  PLazSyncTask = ^TLazSyncTask;
  TLazSyncTask = record
    Cb: TLazUiTaskCb;
    UserData: Pointer;
    DoneEvt: SyncObjs.TEventObject;
    ErrCode: Int32;
    ErrMsg: string;
  end;

  TAsyncDispatcher = class
  public
    procedure HandleAsync(Data: PtrInt);
    procedure HandleSync(Data: PtrInt);
    procedure HandleAppException(Sender: TObject; E: Exception);
  end;

var
  GMainThreadId: TThreadID;
  GMainThreadIdSet: Boolean = False;
  GAsyncLock: SyncObjs.TCriticalSection = nil;
  GAsyncClosed: Boolean = False;
  GAsyncPending: TFPList = nil;
  GSyncPending: TFPList = nil;
  GAsyncDispatcher: TAsyncDispatcher = nil;
  {$IFDEF MSWINDOWS}
  GAppOwnerHwnd: HWND = 0;
  {$ENDIF}

procedure TAsyncDispatcher.HandleSync(Data: PtrInt);
var
  Node: PLazSyncTask;
  Idx: Integer;
  Found: Boolean;
begin
  Node := PLazSyncTask(Data);
  if Node = nil then Exit;
  Found := False;
  if (GAsyncLock <> nil) and (GSyncPending <> nil) then
  begin
    GAsyncLock.Acquire;
    try
      Idx := GSyncPending.IndexOf(Node);
      if Idx >= 0 then
      begin
        GSyncPending.Delete(Idx);
        Found := True;
      end;
    finally
      GAsyncLock.Release;
    end;
  end;
  if not Found then Exit;
  try
    Node^.ErrCode := LAZ_OK;
    Node^.ErrMsg := '';
    if Assigned(Node^.Cb) then
      Node^.Cb(Node^.UserData);
  except
    on E: Exception do
    begin
      Node^.ErrCode := LAZ_ERR_EXCEPTION;
      Node^.ErrMsg := E.Message;
    end;
  end;
  // Signal waiter as the VERY LAST action; worker thread owns and frees Node.
  if Node^.DoneEvt <> nil then
    Node^.DoneEvt.SetEvent;
end;

procedure TAsyncDispatcher.HandleAsync(Data: PtrInt);
var
  Node: PLazAsyncTask;
  Idx: Integer;
  Found: Boolean;
begin
  Node := PLazAsyncTask(Data);
  if Node = nil then Exit;
  Found := False;
  if (GAsyncLock <> nil) and (GAsyncPending <> nil) then
  begin
    GAsyncLock.Acquire;
    try
      Idx := GAsyncPending.IndexOf(Node);
      if Idx >= 0 then
      begin
        GAsyncPending.Delete(Idx);
        Found := True;
      end;
    finally
      GAsyncLock.Release;
    end;
  end;
  if not Found then Exit;
  try
    try
      if Assigned(Node^.Cb) then
        Node^.Cb(Node^.UserData);
    except
      on E: Exception do
        LazSetError(LAZ_ERR_EXCEPTION, E.Message);
    end;
  finally
    if Assigned(Node^.Dtor) then
    begin
      try
        Node^.Dtor(Node^.UserData);
      except
      end;
    end;
    Dispose(Node);
  end;
end;

procedure TAsyncDispatcher.HandleAppException(Sender: TObject; E: Exception);
begin
  // Prevent unhandled LCL exceptions raised inside widgetset/layout callbacks
  // from popping up a blocking modal dialog and hanging headless/C++ hosts.
  if E <> nil then
    LazSetError(LAZ_ERR_EXCEPTION, E.Message)
  else
    LazSetError(LAZ_ERR_EXCEPTION, 'Unhandled LCL exception');
end;

procedure laz_app_init; LAZ_CALL;
begin
  LazClearError;
  GMainThreadId := GetCurrentThreadId;
  GMainThreadIdSet := True;
  {$IFDEF LAZ_STATIC_LIB}
  LazStaticDrainRegQueue;
  {$ENDIF}
  try
    {$IFDEF MSWINDOWS}
    {$PUSH}{$WARN 5044 OFF}
    // In DLL mode (IsLibrary = True), LCL's TWin32WidgetSet skips CreateAppHandle.
    // Creating a hidden owner HWND and registering it as WidgetSet.AppHandle prevents
    // Win32 error 1406 (ERROR_TLW_WITH_WSCHILD) in controls such as TStatusBar.
    if (WidgetSet <> nil) and (WidgetSet.AppHandle = 0) then
    begin
      GAppOwnerHwnd := Windows.CreateWindowExW(
        0, 'STATIC', 'lazcpp_app', WS_POPUP,
        0, 0, 0, 0, 0, 0, HInstance, nil);
      if GAppOwnerHwnd <> 0 then
        WidgetSet.AppHandle := GAppOwnerHwnd;
    end;
    Application.MainFormOnTaskBar := True;
    {$POP}
    {$ENDIF}
    Application.Scaled := True;
    if (Application <> nil) and (not Assigned(Application.OnException)) and (GAsyncDispatcher <> nil) then
      Application.OnException := @GAsyncDispatcher.HandleAppException;
    Application.Initialize;
    {$IFDEF MSWINDOWS}
    // LAB-22: In DLL mode, TWin32ThemeServices initializes during DLL_PROCESS_ATTACH
    // before Application.Initialize, and WidgetSet.AppHandle is a STATIC owner HWND
    // that never dispatches WM_THEMECHANGED. Refresh theme state after
    // Application.Initialize (outside DLL_PROCESS_ATTACH) so controls like TTabSheet
    // pick up live UxTheme state and render active visual styles from the first frame
    // instead of falling back to unthemed clBtnFace.
    if (WidgetSet <> nil) and (ThemeServices <> nil) then
      ThemeServices.UpdateThemes;
    {$ENDIF}
    {$IFDEF UNIX}
    LazRestoreNumericLocale;
    {$ENDIF}
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    // Pre-initialize lazy Qt5/Qt6 device contexts while QApplication is live so
    // TQtWidgetSet.Destroy does not construct a QPixmap/QPainter during .so teardown.
    QtDefaultContext;
    QtScreenContext;
    {$ENDIF}
    {$IFDEF LCLGTK3}
    LazGtk3InstallCompactCss;
    {$ENDIF}
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_app_run; LAZ_CALL;
begin
  LazClearError;
  try
    try
      Application.Run;
    finally
      LazCancelPendingSyncTasks(False);
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_app_terminate; LAZ_CALL;
begin
  LazClearError;
  try
    if Application <> nil then
      Application.Terminate;
    LazCancelPendingSyncTasks(False);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

{$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
var
  GProcessMsgDepth: Integer = 0;
{$ENDIF}

procedure laz_app_process_messages; LAZ_CALL;
begin
  LazClearError;
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  Inc(GProcessMsgDepth);
  try
  {$ENDIF}
  try
    if Application <> nil then
      Application.ProcessMessages;
    CheckSynchronize(0);
    {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
    // LAB-15: LCL Qt5/Qt6 destroys QWidgets via QObject_deleteLater(), which Qt's
    // QAbstractEventDispatcher::processEvents does not flush outside QEventLoop::exec().
    // Flush DeferredDelete only at top-level (non-reentrant, non-modal) to avoid UAF on
    // widgets currently on the active event/modal call stack.
    if (GProcessMsgDepth = 1) and ((Application = nil) or (Application.ModalLevel = 0)) and
       (QCoreApplication_instance() <> nil) then
      QCoreApplication_sendPostedEvents(nil, Integer(QEventDeferredDelete));
    {$ENDIF}
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
  {$IF DEFINED(LCLQT5) OR DEFINED(LCLQT6)}
  finally
    Dec(GProcessMsgDepth);
  end;
  {$ENDIF}
end;

procedure laz_app_set_title(Title: PChar); LAZ_CALL;
begin
  LazClearError;
  try
    if Application = nil then Exit;
    if Title <> nil then
      Application.Title := string(Title)
    else
      Application.Title := '';
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_app_get_title: PChar; LAZ_CALL;
begin
  Result := PChar('');
  try
    if Application <> nil then
      Result := LazRetStr(Application.Title);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_app_create_form: TLazHandle; LAZ_CALL;
var
  F: TForm;
begin
  Result := nil;
  LazClearError;
  try
    Application.CreateForm(TForm, F);
    Result := F;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_app_main_form: TLazHandle; LAZ_CALL;
begin
  if Application <> nil then
    Result := Application.MainForm
  else
    Result := nil;
end;

function laz_is_ui_thread: Int32; LAZ_CALL;
begin
  if GMainThreadIdSet and (GetCurrentThreadId = GMainThreadId) then
    Result := 1
  else if GetCurrentThreadId = MainThreadID then
    Result := 1
  else
    Result := 0;
end;

function laz_run_on_ui(TaskCb: TLazUiTaskCb; UserData: Pointer): Int32; LAZ_CALL;
var
  Node: PLazSyncTask;
  Rc: Int32;
  Msg: string;
  Queued: Boolean;
begin
  LazClearError;
  if not Assigned(TaskCb) then
    Exit(LAZ_ERR_INVALID);
  try
    if laz_is_ui_thread <> 0 then
    begin
      TaskCb(UserData);
      Exit(LAZ_OK);
    end;
    if GAsyncLock = nil then
    begin
      LazSetError(LAZ_ERR_INVALID, 'laz_run_on_ui: UI dispatcher unavailable');
      Exit(LAZ_ERR_INVALID);
    end;
    New(Node);
    Node^.Cb := TaskCb;
    Node^.UserData := UserData;
    Node^.DoneEvt := SyncObjs.TEventObject.Create(nil, True, False, '');
    Node^.ErrCode := LAZ_OK;
    Node^.ErrMsg := '';
    Queued := False;
    try
      GAsyncLock.Acquire;
      try
        if GAsyncClosed or (Application = nil) or Application.Terminated or
           (GSyncPending = nil) or (GAsyncDispatcher = nil) then
        begin
          LazSetError(LAZ_ERR_INVALID, 'laz_run_on_ui: UI dispatcher unavailable');
          Exit(LAZ_ERR_INVALID);
        end;
        GSyncPending.Add(Node);
        try
          Application.QueueAsyncCall(@GAsyncDispatcher.HandleSync, PtrInt(Node));
          Queued := True;
        except
          on E: Exception do
          begin
            GSyncPending.Remove(Node);
            LazSetError(LAZ_ERR_EXCEPTION, E.Message);
            Exit(LAZ_ERR_EXCEPTION);
          end;
        end;
      finally
        GAsyncLock.Release;
      end;
      if Queued then
        Node^.DoneEvt.WaitFor(INFINITE);
      Rc := Node^.ErrCode;
      Msg := Node^.ErrMsg;
    finally
      Node^.DoneEvt.Free;
      Dispose(Node);
    end;
    if Rc <> LAZ_OK then
      LazSetError(Rc, Msg);
    Result := Rc;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
end;

function laz_post_to_ui(TaskCb: TLazUiTaskCb; UserData: Pointer; Dtor: TLazDtorCb): Int32; LAZ_CALL;
var
  Node: PLazAsyncTask;
begin
  LazClearError;
  if not Assigned(TaskCb) then
  begin
    if Assigned(Dtor) then Dtor(UserData);
    Exit(LAZ_ERR_INVALID);
  end;
  if GAsyncLock = nil then
  begin
    if Assigned(Dtor) then Dtor(UserData);
    LazSetError(LAZ_ERR_INVALID, 'laz_post_to_ui: async dispatcher unavailable');
    Exit(LAZ_ERR_INVALID);
  end;
  New(Node);
  Node^.Cb := TaskCb;
  Node^.UserData := UserData;
  Node^.Dtor := Dtor;
  try
    GAsyncLock.Acquire;
    try
      if GAsyncClosed or (Application = nil) or
         (GAsyncPending = nil) or (GAsyncDispatcher = nil) then
      begin
        if Assigned(Dtor) then
        begin
          try Dtor(UserData); except end;
        end;
        Dispose(Node);
        LazSetError(LAZ_ERR_INVALID, 'laz_post_to_ui: async dispatcher unavailable');
        Exit(LAZ_ERR_INVALID);
      end;
      GAsyncPending.Add(Node);
      try
        Application.QueueAsyncCall(@GAsyncDispatcher.HandleAsync, PtrInt(Node));
      except
        on E: Exception do
        begin
          GAsyncPending.Remove(Node);
          if Assigned(Dtor) then
          begin
            try Dtor(UserData); except end;
          end;
          Dispose(Node);
          LazSetError(LAZ_ERR_EXCEPTION, E.Message);
          Exit(LAZ_ERR_EXCEPTION);
        end;
      end;
    finally
      GAsyncLock.Release;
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

procedure laz_show_message(Msg: PChar); LAZ_CALL;
begin
  LazClearError;
  try
    if Msg <> nil then
      ShowMessage(string(Msg))
    else
      ShowMessage('');
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_message_dlg(Msg: PChar; DlgType: Int32; ButtonsMask: UInt32): Int32; LAZ_CALL;
var
  Btns: TMsgDlgButtons;
  B: TMsgDlgBtn;
  DT: TMsgDlgType;
begin
  Result := mrNone;
  LazClearError;
  try
    Btns := [];
    for B := Low(TMsgDlgBtn) to High(TMsgDlgBtn) do
      if (ButtonsMask and (UInt32(1) shl Ord(B))) <> 0 then
        Include(Btns, B);
    if (DlgType >= Ord(Low(TMsgDlgType))) and (DlgType <= Ord(High(TMsgDlgType))) then
      DT := TMsgDlgType(DlgType)
    else
      DT := mtInformation;
    if Msg <> nil then
      Result := MessageDlg(string(Msg), DT, Btns, 0)
    else
      Result := MessageDlg('', DT, Btns, 0);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_dialog_execute(DlgObj: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  LazClearError;
  if DlgObj = nil then Exit;
  try
    if TObject(DlgObj) is TCommonDialog then
    begin
      if TCommonDialog(DlgObj).Execute then Result := 1;
    end
    else if TObject(DlgObj) is TCustomTaskDialog then
    begin
      if TCustomTaskDialog(DlgObj).Execute then Result := 1;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_clipboard_get_text: PChar; LAZ_CALL;
{$IFDEF MSWINDOWS}
var
  Attempt: Integer;
  S: string;
{$ENDIF}
{$IFDEF LCLGTK3}
var
  Dpy: PGdkDisplay;
{$ENDIF}
begin
  Result := PChar('');
  LazClearError;
  {$IFDEF MSWINDOWS}
  for Attempt := 1 to 5 do
  begin
    try
      S := Clipboard.AsText;
      // LCL TWin32WidgetSet.ClipboardGetData returns '' without throwing when OpenClipboard is contended.
      if (S <> '') or (not Windows.IsClipboardFormatAvailable(Windows.CF_UNICODETEXT)) or (Attempt = 5) then
      begin
        Result := LazRetStr(S);
        Exit;
      end;
      Sleep(10);
    except
      on E: Exception do
      begin
        if Attempt = 5 then
          LazSetError(LAZ_ERR_EXCEPTION, E.Message)
        else
          Sleep(10);
      end;
    end;
  end;
  {$ELSE}
  try
    {$IFDEF LCLGTK3}
    // LAB-17: On headless Pure Wayland (no GdkSeat), GTK3 clipboard calls crash in libgdk-3.
    Dpy := gdk_display_get_default();
    if (Dpy = nil) or (gdk_display_get_default_seat(Dpy) = nil) then
      Exit;
    {$ENDIF}
    Result := LazRetStr(Clipboard.AsText);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
  {$ENDIF}
end;

procedure laz_clipboard_set_text(Text: PChar); LAZ_CALL;
{$IFDEF MSWINDOWS}
var
  Attempt: Integer;
  Want, WantNorm, GotNorm: string;
{$ENDIF}
{$IFDEF LCLGTK3}
var
  Dpy: PGdkDisplay;
{$ENDIF}
begin
  LazClearError;
  {$IFDEF MSWINDOWS}
  if Text <> nil then Want := string(Text) else Want := '';
  WantNorm := StringReplace(Want, #13#10, #10, [rfReplaceAll]);
  for Attempt := 1 to 5 do
  begin
    try
      Clipboard.AsText := Want;
      GotNorm := StringReplace(Clipboard.AsText, #13#10, #10, [rfReplaceAll]);
      if GotNorm = WantNorm then
        Exit;
      if Attempt < 5 then
        Sleep(10);
    except
      on E: Exception do
      begin
        if Attempt = 5 then
          LazSetError(LAZ_ERR_EXCEPTION, E.Message)
        else
          Sleep(10);
      end;
    end;
  end;
  {$ELSE}
  try
    {$IFDEF LCLGTK3}
    // LAB-17: On headless Pure Wayland (no GdkSeat), gtk_clipboard_set_with_data crashes in
    // gdk_wayland_selection_add_targets_libgtk_only.
    Dpy := gdk_display_get_default();
    if (Dpy = nil) or (gdk_display_get_default_seat(Dpy) = nil) then
      Exit;
    {$ENDIF}
    if Text <> nil then
      Clipboard.AsText := string(Text)
    else
      Clipboard.AsText := '';
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
  {$ENDIF}
end;

function laz_class_name(Obj: TLazHandle): PChar; LAZ_CALL;
begin
  if Obj = nil then Exit(PChar(''));
  Result := LazRetStr(TObject(Obj).ClassName);
end;

function laz_inherits_from(Obj: TLazHandle; ClassName: PChar): Int32; LAZ_CALL;
var
  C: TClass;
  TargetName: string;
begin
  Result := 0;
  if (Obj = nil) or (ClassName = nil) then Exit;
  TargetName := string(ClassName);
  C := TObject(Obj).ClassType;
  while C <> nil do
  begin
    if SameText(C.ClassName, TargetName) then
      Exit(1);
    C := C.ClassParent;
  end;
end;

function laz_find_component(Root: TLazHandle; Name: PChar): TLazHandle; LAZ_CALL;
begin
  Result := nil;
  if (Root = nil) or (Name = nil) then Exit;
  if TObject(Root) is TComponent then
    Result := TComponent(Root).FindComponent(string(Name));
end;

function laz_component_count(Root: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Root <> nil) and (TObject(Root) is TComponent) then
    Result := TComponent(Root).ComponentCount;
end;

function laz_component_at(Root: TLazHandle; Index: Int32): TLazHandle; LAZ_CALL;
var
  C: TComponent;
begin
  Result := nil;
  if (Root <> nil) and (TObject(Root) is TComponent) then
  begin
    C := TComponent(Root);
    if (Index >= 0) and (Index < C.ComponentCount) then
      Result := C.Components[Index];
  end;
end;

procedure laz_set_parent(Ctrl, Parent: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      if (Parent <> nil) and (TObject(Parent) is TWinControl) then
        TControl(Ctrl).Parent := TWinControl(Parent)
      else
        TControl(Ctrl).Parent := nil;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_get_parent(Ctrl: TLazHandle): TLazHandle; LAZ_CALL;
begin
  Result := nil;
  if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    Result := TControl(Ctrl).Parent;
end;

function LazCheckControlBounds(Left, Top, Width, Height: Int64; out ErrMsg: string): Boolean;
begin
  Result := False;
  ErrMsg := '';
  if (Left < -LAZ_MAX_CONTROL_COORD) or (Left > LAZ_MAX_CONTROL_COORD) or
     (Top < -LAZ_MAX_CONTROL_COORD) or (Top > LAZ_MAX_CONTROL_COORD) then
  begin
    ErrMsg := 'Control coordinates exceed LCL safe range (-100000..100000)';
    Exit;
  end;
  if (Width < -LAZ_MAX_CONTROL_DIM) or (Width > LAZ_MAX_CONTROL_DIM) or
     (Height < -LAZ_MAX_CONTROL_DIM) or (Height > LAZ_MAX_CONTROL_DIM) then
  begin
    ErrMsg := 'Control dimensions exceed LCL safe range (-100000..100000)';
    Exit;
  end;
  if (Width > 0) and (Height > 0) and (Width * Height > LAZ_MAX_CONTROL_PIXELS) then
  begin
    ErrMsg := 'Control area exceeds safe pixel limit (64 MP)';
    Exit;
  end;
  Result := True;
end;

procedure laz_set_bounds(Ctrl: TLazHandle; Left, Top, Width, Height: Int32); LAZ_CALL;
var
  ErrMsg: string;
begin
  LazClearError;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      // LAB-31: Guard LCL TControl.DoSetBounds (>100000 RaiseGDBException SIGFPE),
      // extreme coordinates (ChangeBounds overflow), and >64 MP Qt QPixmap OOM.
      if not LazCheckControlBounds(Left, Top, Width, Height, ErrMsg) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'laz_set_bounds: ' + ErrMsg);
        Exit;
      end;
      TControl(Ctrl).SetBounds(Left, Top, Width, Height);
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_get_bounds(Ctrl: TLazHandle; Left, Top, Width, Height: PInt32); LAZ_CALL;
var
  C: TControl;
begin
  if Left <> nil then Left^ := 0;
  if Top <> nil then Top^ := 0;
  if Width <> nil then Width^ := 0;
  if Height <> nil then Height^ := 0;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      C := TControl(Ctrl);
      if Left <> nil then Left^ := C.Left;
      if Top <> nil then Top^ := C.Top;
      if Width <> nil then Width^ := C.Width;
      if Height <> nil then Height^ := C.Height;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_get_client_size(Ctrl: TLazHandle; Width, Height: PInt32); LAZ_CALL;
var
  C: TControl;
begin
  if Width <> nil then Width^ := 0;
  if Height <> nil then Height^ := 0;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      C := TControl(Ctrl);
      if Width <> nil then Width^ := C.ClientWidth;
      if Height <> nil then Height^ := C.ClientHeight;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_set_client_size(Ctrl: TLazHandle; Width, Height: Int32); LAZ_CALL;
var
  C: TControl;
  ErrMsg: string;
  FrameW, FrameH, CheckW, CheckH: Int64;
begin
  LazClearError;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      C := TControl(Ctrl);
      // Before handle creation on TCustomForm, FClientWidth/FClientHeight can lag behind
      // Width/Height (e.g. right after loading an .lfm), causing SetClientSize to inflate
      // Width by (Width - staleClientWidth). Setting bounds directly avoids inflation.
      if (C is TCustomForm) and (not TCustomForm(C).HandleAllocated) then
      begin
        CheckW := Width;
        CheckH := Height;
      end
      else
      begin
        FrameW := Int64(C.Width) - Int64(C.ClientWidth);
        FrameH := Int64(C.Height) - Int64(C.ClientHeight);
        if FrameW < 0 then FrameW := 0;
        if FrameH < 0 then FrameH := 0;
        CheckW := Int64(Width) + FrameW;
        CheckH := Int64(Height) + FrameH;
      end;
      // LAB-31: Guard LCL TControl.DoSetBounds (>100000 RaiseGDBException SIGFPE)
      // and >64 MP Qt QPixmap OOM, accounting for window frame chrome.
      if (not LazCheckControlBounds(0, 0, Width, Height, ErrMsg)) or
         (not LazCheckControlBounds(0, 0, CheckW, CheckH, ErrMsg)) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'laz_set_client_size: ' + ErrMsg);
        Exit;
      end;
      if (C is TCustomForm) and (not TCustomForm(C).HandleAllocated) then
        C.SetBounds(C.Left, C.Top, Width, Height)
      else
      begin
        C.ClientWidth := Width;
        C.ClientHeight := Height;
      end;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_get_hwnd(WinCtrl: TLazHandle): PtrUInt; LAZ_CALL;
begin
  Result := 0;
  LazClearError;
  try
    if (WinCtrl <> nil) and (TObject(WinCtrl) is TWinControl) then
      Result := PtrUInt(TWinControl(WinCtrl).Handle);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_show(Ctrl: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
      TControl(Ctrl).Show;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_hide(Ctrl: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
      TControl(Ctrl).Hide;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_focus(WinCtrl: TLazHandle); LAZ_CALL;
begin
  try
    if (WinCtrl <> nil) and (TObject(WinCtrl) is TWinControl) then
      if TWinControl(WinCtrl).CanFocus then
        TWinControl(WinCtrl).SetFocus;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_focused(WinCtrl: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  try
    if (WinCtrl <> nil) and (TObject(WinCtrl) is TWinControl) then
      if TWinControl(WinCtrl).Focused then Result := 1;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_invalidate(Ctrl: TLazHandle); LAZ_CALL;
begin
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
      TControl(Ctrl).Invalidate;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_repaint(Ctrl: TLazHandle); LAZ_CALL;
begin
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
    begin
      {$IFDEF LCLCocoa}
      if (TObject(Ctrl) is TGraphicControl) and (TControl(Ctrl).Parent <> nil) then
      begin
        TControl(Ctrl).Invalidate;
        TControl(Ctrl).Parent.Repaint;
        Exit;
      end;
      {$ENDIF}
      TControl(Ctrl).Repaint;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_bring_to_front(Ctrl: TLazHandle); LAZ_CALL;
begin
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
      TControl(Ctrl).BringToFront;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_send_to_back(Ctrl: TLazHandle); LAZ_CALL;
begin
  try
    if (Ctrl <> nil) and (TObject(Ctrl) is TControl) then
      TControl(Ctrl).SendToBack;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_control_count(WinCtrl: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (WinCtrl <> nil) and (TObject(WinCtrl) is TWinControl) then
    Result := TWinControl(WinCtrl).ControlCount;
end;

function laz_control_at(WinCtrl: TLazHandle; Index: Int32): TLazHandle; LAZ_CALL;
var
  W: TWinControl;
begin
  Result := nil;
  if (WinCtrl <> nil) and (TObject(WinCtrl) is TWinControl) then
  begin
    W := TWinControl(WinCtrl);
    if (Index >= 0) and (Index < W.ControlCount) then
      Result := W.Controls[Index];
  end;
end;

function laz_form_show_modal(FormObj: TLazHandle): Int32; LAZ_CALL;
begin
  Result := mrNone;
  LazClearError;
  try
    if (FormObj <> nil) and (TObject(FormObj) is TCustomForm) then
      Result := TCustomForm(FormObj).ShowModal;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_form_close(FormObj: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  try
    if (FormObj <> nil) and (TObject(FormObj) is TCustomForm) then
      TCustomForm(FormObj).Close;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_button_click(BtnObj: TLazHandle); LAZ_CALL;
begin
  LazClearError;
  try
    if (BtnObj <> nil) and (TObject(BtnObj) is TControl) then
      TControlAccess(BtnObj).Click;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

// TStrings
function laz_strings_count(Strs: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Strs <> nil) and (TObject(Strs) is TStrings) then
    Result := TStrings(Strs).Count;
end;

function laz_strings_get(Strs: TLazHandle; Index: Int32): PChar; LAZ_CALL;
var
  S: TStrings;
begin
  Result := PChar('');
  if (Strs <> nil) and (TObject(Strs) is TStrings) then
  begin
    S := TStrings(Strs);
    if (Index >= 0) and (Index < S.Count) then
      Result := LazRetStr(S[Index]);
  end;
end;

procedure laz_strings_set(Strs: TLazHandle; Index: Int32; Value: PChar); LAZ_CALL;
var
  S: TStrings;
begin
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
    begin
      S := TStrings(Strs);
      if (Index >= 0) and (Index < S.Count) then
        if Value <> nil then S[Index] := string(Value) else S[Index] := '';
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_strings_add(Strs: TLazHandle; Value: PChar): Int32; LAZ_CALL;
begin
  Result := -1;
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
      if Value <> nil then
        Result := TStrings(Strs).Add(string(Value))
      else
        Result := TStrings(Strs).Add('');
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_strings_insert(Strs: TLazHandle; Index: Int32; Value: PChar); LAZ_CALL;
var
  S: TStrings;
begin
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
    begin
      S := TStrings(Strs);
      if (Index >= 0) and (Index <= S.Count) then
      begin
        if Value <> nil then
          S.Insert(Index, string(Value))
        else
          S.Insert(Index, '');
      end
      else
        LazSetError(LAZ_ERR_INVALID, 'laz_strings_insert: index out of range');
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_strings_delete(Strs: TLazHandle; Index: Int32); LAZ_CALL;
var
  S: TStrings;
begin
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
    begin
      S := TStrings(Strs);
      if (Index >= 0) and (Index < S.Count) then
        S.Delete(Index);
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_strings_clear(Strs: TLazHandle); LAZ_CALL;
begin
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
      TStrings(Strs).Clear;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_strings_index_of(Strs: TLazHandle; Value: PChar): Int32; LAZ_CALL;
begin
  Result := -1;
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) and (Value <> nil) then
      Result := TStrings(Strs).IndexOf(string(Value));
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_strings_get_text(Strs: TLazHandle): PChar; LAZ_CALL;
begin
  Result := PChar('');
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
      Result := LazRetStr(TStrings(Strs).Text);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_strings_set_text(Strs: TLazHandle; Value: PChar); LAZ_CALL;
begin
  try
    if (Strs <> nil) and (TObject(Strs) is TStrings) then
      if Value <> nil then TStrings(Strs).Text := string(Value)
      else TStrings(Strs).Text := '';
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

// StringGrid & ValueListEditor
function laz_grid_get_cell(Grid: TLazHandle; Col, Row: Int32): PChar; LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticGridGetCell) then
    Result := GLazStaticGridGetCell(Grid, Col, Row)
  else
    Result := PChar('');
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomStringGrid;
begin
  Result := PChar('');
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
  begin
    G := TCustomStringGrid(Grid);
    if (Col >= 0) and (Col < G.ColCount) and (Row >= 0) and (Row < G.RowCount) then
      Result := LazRetStr(G.Cells[Col, Row]);
  end;
end;
{$ELSE}
begin Result := PChar(''); end;
{$ENDIF}

procedure laz_grid_set_cell(Grid: TLazHandle; Col, Row: Int32; Value: PChar); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticGridSetCell) then
    GLazStaticGridSetCell(Grid, Col, Row, Value);
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomStringGrid;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
  begin
    G := TCustomStringGrid(Grid);
    if (Col >= 0) and (Col < G.ColCount) and (Row >= 0) and (Row < G.RowCount) then
      if Value <> nil then G.Cells[Col, Row] := string(Value)
      else G.Cells[Col, Row] := '';
  end;
end;
{$ELSE}
begin end;
{$ENDIF}

procedure laz_grid_set_col_width(Grid: TLazHandle; Col, WidthPx: Int32); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticGridSetColWidth) then
    GLazStaticGridSetColWidth(Grid, Col, WidthPx);
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomGridAccess;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomGrid) then
  begin
    G := TCustomGridAccess(Grid);
    if (Col >= 0) and (Col < G.ColCount) then
      G.ColWidths[Col] := WidthPx;
  end;
end;
{$ELSE}
begin end;
{$ENDIF}

procedure laz_grid_set_row_height(Grid: TLazHandle; Row, HeightPx: Int32); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticGridSetRowHeight) then
    GLazStaticGridSetRowHeight(Grid, Row, HeightPx);
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  G: TCustomGridAccess;
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomGrid) then
  begin
    G := TCustomGridAccess(Grid);
    if (Row >= 0) and (Row < G.RowCount) then
      G.RowHeights[Row] := HeightPx;
  end;
end;
{$ELSE}
begin end;
{$ENDIF}

procedure laz_grid_clear(Grid: TLazHandle); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticGridClear) then
    GLazStaticGridClear(Grid);
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
begin
  if (Grid <> nil) and (TObject(Grid) is TCustomStringGrid) then
    TCustomStringGrid(Grid).Clean;
end;
{$ELSE}
begin end;
{$ENDIF}

procedure laz_vle_set_value(Vle: TLazHandle; Key, Value: PChar); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticVleSetValue) then
    GLazStaticVleSetValue(Vle, Key, Value);
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
var
  V: TValueListEditor;
  K, Val: string;
begin
  if (Vle <> nil) and (TObject(Vle) is TValueListEditor) and (Key <> nil) then
  begin
    V := TValueListEditor(Vle);
    K := string(Key);
    if Value <> nil then Val := string(Value) else Val := '';
    V.Values[K] := Val;
  end;
end;
{$ELSE}
begin end;
{$ENDIF}

function laz_vle_get_value(Vle: TLazHandle; Key: PChar): PChar; LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticVleGetValue) then
    Result := GLazStaticVleGetValue(Vle, Key)
  else
    Result := PChar('');
end;
{$ELSEIF DEFINED(LAZ_FEAT_GRIDS)}
begin
  Result := PChar('');
  if (Vle <> nil) and (TObject(Vle) is TValueListEditor) and (Key <> nil) then
    Result := LazRetStr(TValueListEditor(Vle).Values[string(Key)]);
end;
{$ELSE}
begin Result := PChar(''); end;
{$ENDIF}

// TreeView
function laz_tree_add_root(Tree: TLazHandle; Text: PChar): TLazHandle; LAZ_CALL;
var
  S: string;
begin
  Result := nil;
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
  begin
    if Text <> nil then S := string(Text) else S := '';
    Result := TCustomTreeView(Tree).Items.Add(nil, S);
  end;
end;

function laz_tree_add_child(Tree, ParentNode: TLazHandle; Text: PChar): TLazHandle; LAZ_CALL;
var
  S: string;
begin
  Result := nil;
  try
    if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    begin
      if (ParentNode <> nil) and (not (TObject(ParentNode) is TTreeNode)) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'laz_tree_add_child: ParentNode must be nil or TTreeNode');
        Exit;
      end;
      if Text <> nil then S := string(Text) else S := '';
      Result := TCustomTreeView(Tree).Items.AddChild(TTreeNode(ParentNode), S);
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_tree_node_get_text(Node: TLazHandle): PChar; LAZ_CALL;
begin
  Result := PChar('');
  if (Node <> nil) and (TObject(Node) is TTreeNode) then
    Result := LazRetStr(TTreeNode(Node).Text);
end;

procedure laz_tree_node_set_text(Node: TLazHandle; Text: PChar); LAZ_CALL;
begin
  if (Node <> nil) and (TObject(Node) is TTreeNode) then
    if Text <> nil then TTreeNode(Node).Text := string(Text)
    else TTreeNode(Node).Text := '';
end;

procedure laz_tree_node_expand(Node: TLazHandle; Recurse: Int32); LAZ_CALL;
begin
  if (Node <> nil) and (TObject(Node) is TTreeNode) then
    TTreeNode(Node).Expand(Recurse <> 0);
end;

procedure laz_tree_node_collapse(Node: TLazHandle; Recurse: Int32); LAZ_CALL;
begin
  if (Node <> nil) and (TObject(Node) is TTreeNode) then
    TTreeNode(Node).Collapse(Recurse <> 0);
end;

procedure laz_tree_node_delete(Node: TLazHandle); LAZ_CALL;
begin
  if (Node <> nil) and (TObject(Node) is TTreeNode) then
    TTreeNode(Node).Delete;
end;

function laz_tree_count(Tree: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    Result := TCustomTreeView(Tree).Items.Count;
end;

procedure laz_tree_clear(Tree: TLazHandle); LAZ_CALL;
begin
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    TCustomTreeView(Tree).Items.Clear;
end;

function laz_tree_selected(Tree: TLazHandle): TLazHandle; LAZ_CALL;
begin
  Result := nil;
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    Result := TCustomTreeView(Tree).Selected;
end;

procedure laz_tree_set_selected(Tree, Node: TLazHandle); LAZ_CALL;
begin
  try
    if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    begin
      if (Node <> nil) and (not (TObject(Node) is TTreeNode)) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'laz_tree_set_selected: Node must be nil or TTreeNode');
        Exit;
      end;
      TCustomTreeView(Tree).Selected := TTreeNode(Node);
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure laz_tree_full_expand(Tree: TLazHandle); LAZ_CALL;
begin
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    TCustomTreeView(Tree).FullExpand;
end;

procedure laz_tree_full_collapse(Tree: TLazHandle); LAZ_CALL;
begin
  if (Tree <> nil) and (TObject(Tree) is TCustomTreeView) then
    TCustomTreeView(Tree).FullCollapse;
end;

// ListView
function laz_lv_add_column(Lv: TLazHandle; Caption: PChar; WidthPx: Int32): TLazHandle; LAZ_CALL;
var
  Col: TListColumn;
begin
  Result := nil;
  if (Lv <> nil) and (TObject(Lv) is TCustomListView) then
  begin
    Col := TCustomListViewAccess(Lv).Columns.Add;
    if Caption <> nil then Col.Caption := string(Caption);
    Col.Width := WidthPx;
    Result := Col;
  end;
end;

function laz_lv_add_item(Lv: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
var
  It: TListItem;
begin
  Result := nil;
  if (Lv <> nil) and (TObject(Lv) is TCustomListView) then
  begin
    It := TCustomListView(Lv).Items.Add;
    if Caption <> nil then It.Caption := string(Caption);
    Result := It;
  end;
end;

function laz_lv_item_get_caption(Item: TLazHandle): PChar; LAZ_CALL;
begin
  Result := PChar('');
  if (Item <> nil) and (TObject(Item) is TListItem) then
    Result := LazRetStr(TListItem(Item).Caption);
end;

procedure laz_lv_item_set_caption(Item: TLazHandle; Caption: PChar); LAZ_CALL;
begin
  if (Item <> nil) and (TObject(Item) is TListItem) then
    if Caption <> nil then TListItem(Item).Caption := string(Caption)
    else TListItem(Item).Caption := '';
end;

procedure laz_lv_item_add_sub(Item: TLazHandle; SubText: PChar); LAZ_CALL;
begin
  if (Item <> nil) and (TObject(Item) is TListItem) then
    if SubText <> nil then TListItem(Item).SubItems.Add(string(SubText))
    else TListItem(Item).SubItems.Add('');
end;

function laz_lv_item_get_sub(Item: TLazHandle; Index: Int32): PChar; LAZ_CALL;
var
  Subs: TStrings;
begin
  Result := PChar('');
  if (Item <> nil) and (TObject(Item) is TListItem) then
  begin
    Subs := TListItem(Item).SubItems;
    if (Index >= 0) and (Index < Subs.Count) then
      Result := LazRetStr(Subs[Index]);
  end;
end;

function laz_lv_item_get_checked(Item: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Item <> nil) and (TObject(Item) is TListItem) then
    if TListItem(Item).Checked then Result := 1;
end;

procedure laz_lv_item_set_checked(Item: TLazHandle; Checked: Int32); LAZ_CALL;
begin
  if (Item <> nil) and (TObject(Item) is TListItem) then
    TListItem(Item).Checked := Checked <> 0;
end;

function laz_lv_count(Lv: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Lv <> nil) and (TObject(Lv) is TCustomListView) then
    Result := TCustomListView(Lv).Items.Count;
end;

function laz_lv_selected(Lv: TLazHandle): TLazHandle; LAZ_CALL;
begin
  Result := nil;
  if (Lv <> nil) and (TObject(Lv) is TCustomListView) then
    Result := TCustomListView(Lv).Selected;
end;

procedure laz_lv_clear(Lv: TLazHandle); LAZ_CALL;
begin
  if (Lv <> nil) and (TObject(Lv) is TCustomListView) then
    TCustomListView(Lv).Items.Clear;
end;

// PageControl, Menus, ToolBar, StatusBar
function laz_pc_add_tab(Pc: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
var
  Sheet: TTabSheet;
begin
  Result := nil;
  if (Pc <> nil) and (TObject(Pc) is TPageControl) then
  begin
    Sheet := TTabSheet.Create(TPageControl(Pc));
    Sheet.PageControl := TPageControl(Pc);
    if Caption <> nil then Sheet.Caption := string(Caption);
    Result := Sheet;
  end;
end;

function laz_pc_page_count(Pc: TLazHandle): Int32; LAZ_CALL;
begin
  Result := 0;
  if (Pc <> nil) and (TObject(Pc) is TPageControl) then
    Result := TPageControl(Pc).PageCount;
end;

function laz_pc_get_active_index(Pc: TLazHandle): Int32; LAZ_CALL;
begin
  Result := -1;
  if (Pc <> nil) and (TObject(Pc) is TPageControl) then
    Result := TPageControl(Pc).ActivePageIndex;
end;

procedure laz_pc_set_active_index(Pc: TLazHandle; Index: Int32); LAZ_CALL;
var
  P: TPageControl;
begin
  if (Pc <> nil) and (TObject(Pc) is TPageControl) then
  begin
    P := TPageControl(Pc);
    if (Index >= 0) and (Index < P.PageCount) then
      P.ActivePageIndex := Index;
  end;
end;

function laz_menu_add_item(MenuOrItem: TLazHandle; Caption: PChar): TLazHandle; LAZ_CALL;
var
  ParentItem, NewItem: TMenuItem;
  OwnerComp: TComponent;
begin
  Result := nil;
  if MenuOrItem = nil then Exit;
  if TObject(MenuOrItem) is TMenu then
  begin
    ParentItem := TMenu(MenuOrItem).Items;
    OwnerComp := TMenu(MenuOrItem);
  end
  else if TObject(MenuOrItem) is TMenuItem then
  begin
    ParentItem := TMenuItem(MenuOrItem);
    OwnerComp := ParentItem;
  end
  else
    Exit;

  NewItem := TMenuItem.Create(OwnerComp);
  if Caption <> nil then NewItem.Caption := string(Caption);
  ParentItem.Add(NewItem);
  Result := NewItem;
end;

procedure laz_menu_set_shortcut(Item: TLazHandle; ShortCutText: PChar); LAZ_CALL;
begin
  if (Item <> nil) and (TObject(Item) is TMenuItem) and (ShortCutText <> nil) then
    TMenuItem(Item).ShortCut := TextToShortCut(string(ShortCutText));
end;

procedure laz_menu_clear(MenuOrItem: TLazHandle); LAZ_CALL;
begin
  if MenuOrItem = nil then Exit;
  if TObject(MenuOrItem) is TMenu then
    TMenu(MenuOrItem).Items.Clear
  else if TObject(MenuOrItem) is TMenuItem then
    TMenuItem(MenuOrItem).Clear;
end;

procedure laz_menu_popup(PopupMenu: TLazHandle; X, Y: Int32); LAZ_CALL;
{$IFDEF LCLGTK3}
var
  Dpy: PGdkDisplay;
{$ENDIF}
begin
  LazClearError;
  if (PopupMenu <> nil) and (TObject(PopupMenu) is TPopupMenu) then
  begin
    try
      // LAB-17: Empty popup menu has nothing to display and triggers a GTK3 Wayland crash
      // when no GdkSeat/input device is attached (e.g., headless Weston compositor).
      if TPopupMenu(PopupMenu).Items.Count = 0 then
        Exit;
      {$IFDEF LCLGTK3}
      Dpy := gdk_display_get_default();
      if (Dpy = nil) or (gdk_display_get_default_seat(Dpy) = nil) then
        Exit;
      {$ENDIF}
      TPopupMenu(PopupMenu).PopUp(X, Y);
    except
      on E: Exception do
        LazSetError(LAZ_ERR_EXCEPTION, E.Message);
    end;
  end;
end;

function laz_toolbar_add_button(Bar: TLazHandle; Caption: PChar; Style: Int32): TLazHandle; LAZ_CALL;
var
  TB: TToolBar;
  Btn: TToolButton;
  NextLeft, I: Integer;
begin
  Result := nil;
  if (Bar <> nil) and (TObject(Bar) is TToolBar) then
  begin
    TB := TToolBar(Bar);
    NextLeft := 1;
    for I := 0 to TB.ButtonCount - 1 do
      if (TB.Buttons[I].Left + TB.Buttons[I].Width) > NextLeft then
        NextLeft := TB.Buttons[I].Left + TB.Buttons[I].Width;
    Btn := TToolButton.Create(TB);
    Btn.Left := NextLeft;
    if Caption <> nil then Btn.Caption := string(Caption);
    if (Style >= Ord(Low(TToolButtonStyle))) and (Style <= Ord(High(TToolButtonStyle))) then
      Btn.Style := TToolButtonStyle(Style);
    if Btn.Style in [tbsSeparator, tbsDivider] then
      Btn.Width := 8;
    Btn.Parent := TB;
    Result := Btn;
  end;
end;

function laz_statusbar_add_panel(Bar: TLazHandle; Text: PChar; WidthPx: Int32): TLazHandle; LAZ_CALL;
var
  SB: TStatusBar;
  P: TStatusPanel;
begin
  Result := nil;
  if (Bar <> nil) and (TObject(Bar) is TStatusBar) then
  begin
    SB := TStatusBar(Bar);
    SB.SimplePanel := False;
    P := SB.Panels.Add;
    if Text <> nil then P.Text := string(Text);
    P.Width := WidthPx;
    Result := P;
  end;
end;

// Canvas, Image, DateTimePicker, TrayIcon
procedure laz_canvas_move_to(CanvasObj: TLazHandle; X, Y: Int32); LAZ_CALL;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
    TCanvas(CanvasObj).MoveTo(X, Y);
end;

procedure laz_canvas_line_to(CanvasObj: TLazHandle; X, Y: Int32); LAZ_CALL;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
    TCanvas(CanvasObj).LineTo(X, Y);
end;

procedure laz_canvas_rectangle(CanvasObj: TLazHandle; X1, Y1, X2, Y2: Int32); LAZ_CALL;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
    TCanvas(CanvasObj).Rectangle(X1, Y1, X2, Y2);
end;

procedure laz_canvas_ellipse(CanvasObj: TLazHandle; X1, Y1, X2, Y2: Int32); LAZ_CALL;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
    TCanvas(CanvasObj).Ellipse(X1, Y1, X2, Y2);
end;

procedure laz_canvas_text_out(CanvasObj: TLazHandle; X, Y: Int32; Text: PChar); LAZ_CALL;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
    if Text <> nil then TCanvas(CanvasObj).TextOut(X, Y, string(Text))
    else TCanvas(CanvasObj).TextOut(X, Y, '');
end;

procedure laz_canvas_set_pen(CanvasObj: TLazHandle; Color: UInt32; Width, Style: Int32); LAZ_CALL;
var
  C: TCanvas;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
  begin
    C := TCanvas(CanvasObj);
    C.Pen.Color := TColor(Color);
    if Width > 0 then C.Pen.Width := Width;
    if (Style >= Ord(Low(TPenStyle))) and (Style <= Ord(High(TPenStyle))) then
      C.Pen.Style := TPenStyle(Style);
  end;
end;

procedure laz_canvas_set_brush(CanvasObj: TLazHandle; Color: UInt32; Style: Int32); LAZ_CALL;
var
  C: TCanvas;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
  begin
    C := TCanvas(CanvasObj);
    C.Brush.Color := TColor(Color);
    if (Style >= Ord(Low(TBrushStyle))) and (Style <= Ord(High(TBrushStyle))) then
      C.Brush.Style := TBrushStyle(Style);
  end;
end;

procedure laz_canvas_set_font(CanvasObj: TLazHandle; Name: PChar; Size: Int32; Color: UInt32; Bold: Int32); LAZ_CALL;
var
  C: TCanvas;
begin
  if (CanvasObj <> nil) and (TObject(CanvasObj) is TCanvas) then
  begin
    C := TCanvas(CanvasObj);
    if (Name <> nil) and (Name^ <> #0) then C.Font.Name := string(Name);
    if Size > 0 then C.Font.Size := Size;
    C.Font.Color := TColor(Color);
    if Bold <> 0 then C.Font.Style := C.Font.Style + [fsBold]
    else C.Font.Style := C.Font.Style - [fsBold];
  end;
end;

procedure laz_canvas_polyline(CanvasObj: TLazHandle; XyPairs: PInt32; PointCount, Closed: Int32); LAZ_CALL;
var
  Pts: array of TPoint;
  I: SizeInt;
begin
  if (CanvasObj = nil) or (XyPairs = nil) or (PointCount < 2) or (PointCount > $1FFFFFFF) or
     not (TObject(CanvasObj) is TCanvas) then
    Exit;
  try
    SetLength(Pts, PointCount);
    for I := 0 to SizeInt(PointCount) - 1 do
    begin
      Pts[I].X := XyPairs[I * 2];
      Pts[I].Y := XyPairs[I * 2 + 1];
    end;
    if Closed <> 0 then
      TCanvas(CanvasObj).Polygon(Pts)
    else
      TCanvas(CanvasObj).Polyline(Pts);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

function laz_canvas_blit_rgba(CanvasObj: TLazHandle; X, Y, Width, Height: Int32;
  Rgba: PByte; StrideBytes: Int32): Int32; LAZ_CALL;
var
  C: TCanvas;
  Bmp: TBitmap;
  RawImg: TRawImage;
  Desc: TRawImageDescription;
  Bpp, DstStride, SrcStride: SizeInt;
  MinStride: Int64;
  RShift, GShift, BShift, AShift, PadShift: Integer;
  HasAlpha, BottomUp, FastPathOk: Boolean;
  Row, Col, DstY: Int32;
  SrcRow, DstRow, SrcPx, DstPx: PByte;
begin
  LazClearError;
  if (CanvasObj = nil) or (Rgba = nil) or (Width <= 0) or (Height <= 0) or
     not (TObject(CanvasObj) is TCanvas) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_canvas_blit_rgba: invalid argument');
    Exit(LAZ_ERR_INVALID);
  end;
  if (Width > LAZ_MAX_IMAGE_DIM) or (Height > LAZ_MAX_IMAGE_DIM) or
     (Int64(Width) * Int64(Height) > LAZ_MAX_IMAGE_PIXELS) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_canvas_blit_rgba: invalid dimensions');
    Exit(LAZ_ERR_INVALID);
  end;
  MinStride := Int64(Width) * 4;
  if StrideBytes = 0 then
    SrcStride := SizeInt(MinStride)
  else if (StrideBytes < 0) or (Int64(StrideBytes) < MinStride) or
          (Int64(Height - 1) * Int64(StrideBytes) + MinStride > Int64(LAZ_MAX_IMAGE_PIXELS) * 4) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_canvas_blit_rgba: invalid stride');
    Exit(LAZ_ERR_INVALID);
  end
  else
    SrcStride := SizeInt(StrideBytes);
  C := TCanvas(CanvasObj);
  Bmp := TBitmap.Create;
  RawImg.Init;
  try
    // Query the widgetset's native 32-bit RGBA description WITHOUT riqfMask.
    // On GTK2, attaching an empty 1-bit mask to a 32-bit RGBA RawImage causes
    // TGtk2WidgetSet.RawImage_CreateBitmaps to set CreateWithAlpha=False and
    // feed 4-bpp data to gdk_pixbuf as 3-bpp RGB (4:3 stretch + color stripes).
    if not WidgetSet.RawImage_QueryDescription([riqfRGB, riqfAlpha], RawImg.Description) then
      RawImg.Description.Init_BPP32_B8G8R8A8_BIO_TTB(Width, Height);
    RawImg.Description.Width := Cardinal(Width);
    RawImg.Description.Height := Cardinal(Height);
    RawImg.Description.MaskBitsPerPixel := 0;
    RawImg.Description.MaskShift := 0;
    Desc := RawImg.Description;
    Bpp := Desc.BitsPerPixel div 8;
    FastPathOk := ((Bpp = 3) or (Bpp = 4)) and (Desc.RedPrec = 8) and (Desc.GreenPrec = 8) and
                  (Desc.BluePrec = 8) and
                  ((Desc.RedShift and 7) = 0) and ((Desc.GreenShift and 7) = 0) and ((Desc.BlueShift and 7) = 0);
    if FastPathOk then
    begin
      RShift := Desc.RedShift div 8;
      GShift := Desc.GreenShift div 8;
      BShift := Desc.BlueShift div 8;
      HasAlpha := (Bpp = 4) and (Desc.AlphaPrec = 8) and ((Desc.AlphaShift and 7) = 0);
      AShift := Desc.AlphaShift div 8;
      if Desc.ByteOrder = riboMSBFirst then
      begin
        RShift := Integer(Bpp) - 1 - RShift;
        GShift := Integer(Bpp) - 1 - GShift;
        BShift := Integer(Bpp) - 1 - BShift;
        if HasAlpha then
          AShift := Integer(Bpp) - 1 - AShift;
      end;
      FastPathOk := (RShift >= 0) and (RShift < Bpp) and
                    (GShift >= 0) and (GShift < Bpp) and
                    (BShift >= 0) and (BShift < Bpp) and
                    ((not HasAlpha) or ((AShift >= 0) and (AShift < Bpp)));
    end;
    if FastPathOk then
    begin
      RawImg.CreateData(False);
      if RawImg.Data <> nil then
      begin
        DstStride := Desc.BytesPerLine;
        PadShift := 6 - RShift - GShift - BShift;
        BottomUp := Desc.LineOrder = riloBottomToTop;
        for Row := 0 to Height - 1 do
        begin
          if BottomUp then DstY := Height - 1 - Row else DstY := Row;
          SrcRow := Rgba + SizeInt(Row) * SrcStride;
          DstRow := RawImg.Data + SizeInt(DstY) * DstStride;
          for Col := 0 to Width - 1 do
          begin
            SrcPx := SrcRow + SizeInt(Col) * 4;
            DstPx := DstRow + SizeInt(Col) * Bpp;
            DstPx[RShift] := SrcPx[0];
            DstPx[GShift] := SrcPx[1];
            DstPx[BShift] := SrcPx[2];
            if HasAlpha then
              DstPx[AShift] := SrcPx[3]
            else if (Bpp = 4) and (PadShift >= 0) and (PadShift <= 3) then
              DstPx[PadShift] := 255;
          end;
        end;
        Bmp.LoadFromRawImage(RawImg, True);
        RawImg.Data := nil;
        RawImg.DataSize := 0;
      end
      else
        FastPathOk := False;
    end;
    if not FastPathOk then
    begin
      RawImg.FreeData;
      Bmp.PixelFormat := pf24bit;
      Bmp.SetSize(Width, Height);
      for Row := 0 to Height - 1 do
      begin
        SrcRow := Rgba + SizeInt(Row) * SrcStride;
        for Col := 0 to Width - 1 do
        begin
          SrcPx := SrcRow + SizeInt(Col) * 4;
          Bmp.Canvas.Pixels[Col, Row] :=
            TColor(UInt32(SrcPx[0]) or (UInt32(SrcPx[1]) shl 8) or (UInt32(SrcPx[2]) shl 16));
        end;
      end;
    end;
    C.Draw(X, Y, Bmp);
    Result := LAZ_OK;
  except
    on E: Exception do
    begin
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
      Result := LAZ_ERR_EXCEPTION;
    end;
  end;
  RawImg.FreeData;
  Bmp.Free;
end;

function ReadLE16(const Buf: array of Byte; Offset: Integer): Word; inline;
begin
  Result := Word(Buf[Offset]) or (Word(Buf[Offset + 1]) shl 8);
end;

function ReadLE32(const Buf: array of Byte; Offset: Integer): LongWord; inline;
begin
  Result := LongWord(Buf[Offset]) or
            (LongWord(Buf[Offset + 1]) shl 8) or
            (LongWord(Buf[Offset + 2]) shl 16) or
            (LongWord(Buf[Offset + 3]) shl 24);
end;

function ReadBE32(const Buf: array of Byte; Offset: Integer): LongWord; inline;
begin
  Result := (LongWord(Buf[Offset]) shl 24) or
            (LongWord(Buf[Offset + 1]) shl 16) or
            (LongWord(Buf[Offset + 2]) shl 8) or
            LongWord(Buf[Offset + 3]);
end;

function LazValidatePNMStream(S: TStream; out ErrMsg: string): Boolean;
var
  Buf: array[0..4095] of Byte;
  BufPos, BufLen: Integer;
  SubType: Integer;
  PW, PH, PMaxVal: Int64;
  OkEOF: Boolean;

  function NextByte(out B: Byte): Boolean;
  begin
    if BufPos >= BufLen then
    begin
      BufLen := S.Read(Buf[0], SizeOf(Buf));
      BufPos := 0;
      if BufLen <= 0 then
      begin
        B := 0;
        Exit(False);
      end;
    end;
    B := Buf[BufPos];
    Inc(BufPos);
    Result := True;
  end;

  function IsWS(B: Byte): Boolean; inline;
  begin
    Result := (B = 9) or (B = 10) or (B = 13) or (B = 32);
  end;

  // LAB-28: Strictly mirror FPC 3.2.2 TFPReaderPNM.ReadInteger while preventing its
  // String[7] stack buffer overflow (require pure ASCII digits, len 1..6, whitespace terminator).
  function ReadPNMUInt(AllowEOF: Boolean; out Val: Int64; out HitEOF: Boolean): Boolean;
  var
    B: Byte;
    Len: Integer;
  begin
    Result := False;
    Val := 0;
    HitEOF := False;
    repeat
      if not NextByte(B) then
      begin
        HitEOF := True;
        Exit(AllowEOF);
      end;
      if B = Ord('#') then
      begin
        repeat
          if not NextByte(B) then
          begin
            HitEOF := True;
            Exit(AllowEOF);
          end;
        until B = 10;
      end
      else if not IsWS(B) then
        Break;
    until False;

    if (B < Ord('0')) or (B > Ord('9')) then
    begin
      ErrMsg := 'invalid non-digit byte in PNM numeric token';
      Exit;
    end;
    Val := B - Ord('0');
    Len := 1;
    repeat
      if not NextByte(B) then
      begin
        HitEOF := True;
        Exit(AllowEOF);
      end;
      if IsWS(B) then
      begin
        Result := True;
        Exit;
      end;
      if (B < Ord('0')) or (B > Ord('9')) then
      begin
        ErrMsg := 'invalid non-digit byte in PNM numeric token';
        Exit;
      end;
      Inc(Len);
      if Len > 6 then
      begin
        ErrMsg := 'PNM numeric token exceeds safe length';
        Exit;
      end;
      Val := Val * 10 + (B - Ord('0'));
    until False;
  end;

var
  Magic: array[0..2] of Byte;
  DummyVal: Int64;
  HitEOF: Boolean;
begin
  Result := False;
  ErrMsg := '';
  S.Position := 0;
  BufPos := 0;
  BufLen := 0;
  if not (NextByte(Magic[0]) and NextByte(Magic[1]) and NextByte(Magic[2])) then
  begin
    ErrMsg := 'truncated PNM header';
    Exit;
  end;
  SubType := Magic[1] - Ord('0');
  if not (SubType in [1..6]) then
  begin
    ErrMsg := 'unsupported PNM subtype';
    Exit;
  end;
  if not IsWS(Magic[2]) then
  begin
    ErrMsg := 'invalid PNM header separator';
    Exit;
  end;
  if not ReadPNMUInt(False, PW, HitEOF) then
  begin
    if ErrMsg = '' then ErrMsg := 'truncated PNM width';
    Exit;
  end;
  if not ReadPNMUInt(False, PH, HitEOF) then
  begin
    if ErrMsg = '' then ErrMsg := 'truncated PNM height';
    Exit;
  end;
  if (PW <= 0) or (PH <= 0) or
     (PW > LAZ_MAX_IMAGE_DIM) or (PH > LAZ_MAX_IMAGE_DIM) or
     (PW * PH > LAZ_MAX_IMAGE_PIXELS) then
  begin
    ErrMsg := 'PNM dimensions exceed safety limit';
    Exit;
  end;
  if SubType in [2, 3, 5, 6] then
  begin
    if not ReadPNMUInt(False, PMaxVal, HitEOF) then
    begin
      if ErrMsg = '' then ErrMsg := 'truncated PNM maxval';
      Exit;
    end;
    if (PMaxVal <= 0) or (PMaxVal > 65535) then
    begin
      ErrMsg := 'invalid PNM maxval';
      Exit;
    end;
  end;
  // ASCII PNM subtypes (P1/P2/P3) also invoke TFPReaderPNM.ReadInteger per sample.
  if SubType in [1, 2, 3] then
  begin
    OkEOF := False;
    while not OkEOF do
    begin
      if not ReadPNMUInt(True, DummyVal, OkEOF) then
        Exit;
    end;
  end;
  S.Position := 0;
  Result := True;
end;

function LazValidateGIFStream(S: TStream; out ErrMsg: string): Boolean;
  function SkipSubBlocks(Stream: TStream; FileSize: Int64): Boolean;
  var
    SubLen: Byte;
  begin
    Result := False;
    SubLen := 0;
    while Stream.Position < FileSize do
    begin
      if Stream.Read(SubLen, 1) <> 1 then Exit;
      if SubLen = 0 then Exit(True);
      if Stream.Position + Int64(SubLen) > FileSize then Exit;
      Stream.Seek(Int64(SubLen), soCurrent);
    end;
  end;

var
  Hdr: array[0..12] of Byte;
  Desc: array[0..8] of Byte;
  SubBuf: array[0..254] of Byte;
  Prefix: array[0..4095] of Word;
  FileSize, PalBytes, Remaining: Int64;
  CoreW, CoreH, ImgW, ImgH: Word;
  Introducer, ExtLabel, BlockSize, LzwMin, SubLen: Byte;
  ClearCode, EOICode, FreeCode, OldCode, CodeSize, CodeMask, Code, Cur: Cardinal;
  Data, Bits: Cardinal;
  I, Steps: Integer;
begin
  Result := False;
  ErrMsg := '';
  Introducer := 0;
  ExtLabel := 0;
  BlockSize := 0;
  LzwMin := 0;
  SubLen := 0;
  FillChar(Hdr, SizeOf(Hdr), 0);
  FillChar(Desc, SizeOf(Desc), 0);
  FillChar(SubBuf, SizeOf(SubBuf), 0);
  FileSize := S.Size;
  if FileSize < 14 then
  begin
    ErrMsg := 'truncated GIF header';
    Exit;
  end;
  S.Position := 0;
  if S.Read(Hdr[0], 13) <> 13 then
  begin
    ErrMsg := 'truncated GIF header';
    Exit;
  end;
  CoreW := ReadLE16(Hdr, 6);
  CoreH := ReadLE16(Hdr, 8);
  if (CoreW = 0) or (CoreH = 0) or
     (CoreW > LAZ_MAX_IMAGE_DIM) or (CoreH > LAZ_MAX_IMAGE_DIM) or
     (Int64(CoreW) * Int64(CoreH) > LAZ_MAX_IMAGE_PIXELS) then
  begin
    ErrMsg := 'GIF dimensions exceed safety limit';
    Exit;
  end;
  if (Hdr[10] and $80) <> 0 then
  begin
    PalBytes := (Int64(1) shl ((Hdr[10] and 7) + 1)) * 3;
    if S.Position + PalBytes > FileSize then
    begin
      ErrMsg := 'GIF global color table extends past end of file';
      Exit;
    end;
    S.Seek(PalBytes, soCurrent);
  end;

  // LAB-30: Walk extensions/sub-blocks with strict EOF checks (guards FPC 3.2.2
  // TFPReaderGif.SkipBlock infinite loop) and validate the first image's LZW stream
  // (guards FPC #42244 uninitialized Prefix/Suffix and FScanLine overflow).
  while S.Position < FileSize do
  begin
    if S.Read(Introducer, 1) <> 1 then Break;
    if Introducer = $3B then
    begin
      S.Position := 0;
      Result := True;
      Exit;
    end
    else if Introducer = $21 then
    begin
      if S.Read(ExtLabel, 1) <> 1 then
      begin
        ErrMsg := 'truncated GIF extension block';
        Exit;
      end;
      if ExtLabel = $F9 then
      begin
        if (S.Read(BlockSize, 1) <> 1) or (BlockSize <> 4) or
           (S.Position + 5 > FileSize) then
        begin
          ErrMsg := 'invalid GIF graphics control extension';
          Exit;
        end;
        S.Seek(4, soCurrent);
        if (S.Read(SubLen, 1) <> 1) or (SubLen <> 0) then
        begin
          ErrMsg := 'unterminated GIF graphics control extension';
          Exit;
        end;
      end
      else if ExtLabel = $01 then
      begin
        if (S.Read(BlockSize, 1) <> 1) or (S.Position + Int64(BlockSize) > FileSize) then
        begin
          ErrMsg := 'truncated GIF plain text extension';
          Exit;
        end;
        S.Seek(Int64(BlockSize), soCurrent);
        if not SkipSubBlocks(S, FileSize) then
        begin
          ErrMsg := 'unterminated GIF plain text extension';
          Exit;
        end;
      end
      else
      begin
        if not SkipSubBlocks(S, FileSize) then
        begin
          ErrMsg := 'unterminated GIF extension block';
          Exit;
        end;
      end;
    end
    else if Introducer = $2C then
    begin
      if S.Position + 9 > FileSize then
      begin
        ErrMsg := 'truncated GIF image descriptor';
        Exit;
      end;
      if S.Read(Desc[0], 9) <> 9 then
      begin
        ErrMsg := 'truncated GIF image descriptor';
        Exit;
      end;
      ImgW := ReadLE16(Desc, 4);
      ImgH := ReadLE16(Desc, 6);
      if (ImgW = 0) or (ImgH = 0) or
         (ImgW > LAZ_MAX_IMAGE_DIM) or (ImgH > LAZ_MAX_IMAGE_DIM) or
         (Int64(ImgW) * Int64(ImgH) > LAZ_MAX_IMAGE_PIXELS) then
      begin
        ErrMsg := 'GIF frame dimensions exceed safety limit';
        Exit;
      end;
      if (Desc[8] and $80) <> 0 then
      begin
        PalBytes := (Int64(1) shl ((Desc[8] and 7) + 1)) * 3;
        if S.Position + PalBytes > FileSize then
        begin
          ErrMsg := 'GIF local color table extends past end of file';
          Exit;
        end;
        S.Seek(PalBytes, soCurrent);
      end;
      if (S.Read(LzwMin, 1) <> 1) or (LzwMin < 2) or (LzwMin > 8) then
      begin
        ErrMsg := 'invalid GIF LZW minimum code size';
        Exit;
      end;

      ClearCode := Cardinal(1) shl LzwMin;
      EOICode := ClearCode + 1;
      FreeCode := ClearCode + 2;
      CodeSize := Cardinal(LzwMin) + 1;
      CodeMask := (Cardinal(1) shl CodeSize) - 1;
      OldCode := 4096;
      Remaining := Int64(ImgW) * Int64(ImgH);
      FillChar(Prefix, SizeOf(Prefix), 0);
      Data := 0;
      Bits := 0;

      while True do
      begin
        if S.Position >= FileSize then
        begin
          ErrMsg := 'unterminated GIF image data';
          Exit;
        end;
        if S.Read(SubLen, 1) <> 1 then
        begin
          ErrMsg := 'truncated GIF image sub-block';
          Exit;
        end;
        if SubLen = 0 then Break;
        if S.Position + Int64(SubLen) > FileSize then
        begin
          ErrMsg := 'truncated GIF image sub-block';
          Exit;
        end;
        if S.Read(SubBuf[0], SubLen) <> SubLen then
        begin
          ErrMsg := 'truncated GIF image sub-block';
          Exit;
        end;
        // Mirror FPC TFPReaderGif.ReadScanLine: loop exits when Remaining = 0 or sub-blocks end,
        // and EOICode only breaks the INNER while loop (NOT the outer byte loop!).
        if Remaining <= 0 then Continue;
        for I := 0 to SubLen - 1 do
        begin
          if Remaining <= 0 then Break;
          Data := Data or (Cardinal(SubBuf[I]) shl Bits);
          Inc(Bits, 8);
          while Bits >= CodeSize do
          begin
            Code := Data and CodeMask;
            Data := Data shr CodeSize;
            Dec(Bits, CodeSize);
            if Code = EOICode then
              Break;
            if Code = ClearCode then
            begin
              CodeSize := Cardinal(LzwMin) + 1;
              CodeMask := (Cardinal(1) shl CodeSize) - 1;
              FreeCode := ClearCode + 2;
              OldCode := 4096;
              Continue;
            end;
            if Code > FreeCode then
            begin
              ErrMsg := 'GIF LZW code out of range';
              Exit;
            end;
            if OldCode = 4096 then
            begin
              if Code >= ClearCode then
              begin
                ErrMsg := 'GIF LZW initial code invalid';
                Exit;
              end;
              if Remaining <= 0 then
              begin
                ErrMsg := 'GIF LZW output exceeds frame dimensions';
                Exit;
              end;
              Dec(Remaining);
              OldCode := Code;
              Continue;
            end;
            Cur := Code;
            Steps := 0;
            if Cur = FreeCode then
            begin
              Cur := OldCode;
              Inc(Steps);
            end;
            while Cur > ClearCode do
            begin
              if (Cur >= FreeCode) or (Steps >= 4096) then
              begin
                ErrMsg := 'GIF LZW dictionary chain invalid';
                Exit;
              end;
              Cur := Prefix[Cur];
              Inc(Steps);
            end;
            if Cur >= ClearCode then
            begin
              ErrMsg := 'GIF LZW dictionary base invalid';
              Exit;
            end;
            Inc(Steps);
            if Remaining < Int64(Steps) then
            begin
              ErrMsg := 'GIF LZW output exceeds frame dimensions';
              Exit;
            end;
            Dec(Remaining, Int64(Steps));
            if FreeCode < 4096 then
            begin
              Prefix[FreeCode] := Word(OldCode);
              if (FreeCode = CodeMask) and (CodeSize < 12) then
              begin
                Inc(CodeSize);
                CodeMask := (Cardinal(1) shl CodeSize) - 1;
              end;
              Inc(FreeCode);
            end;
            OldCode := Code;
          end;
        end;
      end;

      S.Position := 0;
      Result := True;
      Exit;
    end
    else
    begin
      ErrMsg := 'invalid GIF block introducer';
      Exit;
    end;
  end;

  ErrMsg := 'truncated GIF stream';
end;

function LazValidateBMPRLEStreamRange(S: TStream; PixelOffset, StreamEnd: Int64;
  ReadSize, Height: Int64; IsRLE4: Boolean; out ErrMsg: string): Boolean;
var
  Buf: array[0..4095] of Byte;
  BufPos, BufLen: Integer;
  Remaining, Row, LinePos: Int64;
  B0, B1, NibbleCount, ByteCount: Byte;
  WriteNibble: Boolean;

  function Refill: Boolean;
  var
    Want: Int64;
  begin
    if Remaining <= 0 then
    begin
      BufLen := 0;
      BufPos := 0;
      Exit(False);
    end;
    Want := SizeOf(Buf);
    if Want > Remaining then
      Want := Remaining;
    BufLen := S.Read(Buf[0], Integer(Want));
    BufPos := 0;
    if BufLen <= 0 then
      Exit(False);
    Dec(Remaining, BufLen);
    Result := True;
  end;

  function ReadNextByte(out V: Byte): Boolean;
  begin
    if (BufPos >= BufLen) and not Refill then
    begin
      V := 0;
      Exit(False);
    end;
    V := Buf[BufPos];
    Inc(BufPos);
    Result := True;
  end;

  function SkipBytes(Count: Integer): Boolean;
  var
    Avail, Take: Integer;
  begin
    while Count > 0 do
    begin
      Avail := BufLen - BufPos;
      if (Avail <= 0) and not Refill then
        Exit(False);
      Avail := BufLen - BufPos;
      Take := Count;
      if Take > Avail then
        Take := Avail;
      Inc(BufPos, Take);
      Dec(Count, Take);
    end;
    Result := True;
  end;

begin
  Result := False;
  ErrMsg := '';
  if (PixelOffset < 0) or (StreamEnd < PixelOffset) or (StreamEnd > S.Size) then
  begin
    ErrMsg := 'BMP RLE pixel offset out of range';
    Exit;
  end;
  if (ReadSize <= 0) or (Height <= 0) then
  begin
    ErrMsg := 'invalid BMP RLE dimensions';
    Exit;
  end;

  S.Position := PixelOffset;
  Remaining := StreamEnd - PixelOffset;
  BufPos := 0;
  BufLen := 0;

  Row := 0;
  while Row < Height do
  begin
    LinePos := 0;
    WriteNibble := False;
    while True do
    begin
      if (not ReadNextByte(B0)) or (not ReadNextByte(B1)) then
      begin
        ErrMsg := 'truncated BMP RLE stream';
        Exit;
      end;

      if B0 > 0 then
      begin
        if IsRLE4 then
        begin
          NibbleCount := B0;
          if WriteNibble then
          begin
            if LinePos >= ReadSize then
            begin
              ErrMsg := 'BMP RLE4 data exceeds scanline buffer';
              Exit;
            end;
            Inc(LinePos);
            Dec(NibbleCount);
          end;
          ByteCount := (NibbleCount + 1) div 2;
          if LinePos + ByteCount > ReadSize then
          begin
            ErrMsg := 'BMP RLE4 data exceeds scanline buffer';
            Exit;
          end;
          WriteNibble := (NibbleCount and 1) = 1;
          Inc(LinePos, ByteCount);
          if WriteNibble then
            Dec(LinePos);
        end
        else
        begin
          if LinePos + B0 > ReadSize then
          begin
            ErrMsg := 'BMP RLE8 data exceeds scanline buffer';
            Exit;
          end;
          Inc(LinePos, B0);
        end;
      end
      else
      begin
        case B1 of
          0: Break; // End of scanline
          1:
            begin
              // End of bitmap: reject early EOB because TLazReaderDIB still calls
              // ReadScanLine on remaining rows without checking Stream.Read return.
              if Row < Height - 1 then
              begin
                ErrMsg := 'early BMP RLE end-of-bitmap marker';
                Exit;
              end;
              S.Position := 0;
              Result := True;
              Exit;
            end;
          2:
            begin
              ErrMsg := 'unsupported BMP RLE delta escape';
              Exit;
            end;
        else
          if IsRLE4 then
          begin
            NibbleCount := B1;
            ByteCount := (NibbleCount + 1) div 2;
            if not SkipBytes(ByteCount) then
            begin
              ErrMsg := 'truncated BMP RLE4 literal run';
              Exit;
            end;
            if WriteNibble then
            begin
              while True do
              begin
                if LinePos >= ReadSize then
                begin
                  ErrMsg := 'BMP RLE4 data exceeds scanline buffer';
                  Exit;
                end;
                Inc(LinePos);
                Dec(NibbleCount);
                if NibbleCount = 0 then
                begin
                  WriteNibble := False;
                  Break;
                end;
                if LinePos >= ReadSize then
                begin
                  ErrMsg := 'BMP RLE4 data exceeds scanline buffer';
                  Exit;
                end;
                Dec(NibbleCount);
                if NibbleCount = 0 then
                  Break;
              end;
            end
            else
            begin
              if LinePos + ByteCount > ReadSize then
              begin
                ErrMsg := 'BMP RLE4 data exceeds scanline buffer';
                Exit;
              end;
              WriteNibble := (NibbleCount and 1) = 1;
              Inc(LinePos, ByteCount);
              if WriteNibble then
                Dec(LinePos);
            end;
            if (ByteCount and 1) = 1 then
            begin
              if not SkipBytes(1) then
              begin
                ErrMsg := 'truncated BMP RLE4 padding byte';
                Exit;
              end;
            end;
          end
          else
          begin
            if LinePos + B1 > ReadSize then
            begin
              ErrMsg := 'BMP RLE8 data exceeds scanline buffer';
              Exit;
            end;
            if not SkipBytes(B1) then
            begin
              ErrMsg := 'truncated BMP RLE8 literal run';
              Exit;
            end;
            Inc(LinePos, B1);
            if (B1 and 1) = 1 then
            begin
              if not SkipBytes(1) then
              begin
                ErrMsg := 'truncated BMP RLE8 padding byte';
                Exit;
              end;
            end;
          end;
        end;
      end;
    end;
    Inc(Row);
  end;

  S.Position := 0;
  Result := True;
end;

function LazValidateBMPRLEStream(S: TStream; PixelOffset: Int64; ReadSize: Int64;
  Height: Int64; IsRLE4: Boolean; out ErrMsg: string): Boolean;
begin
  Result := LazValidateBMPRLEStreamRange(S, PixelOffset, S.Size, ReadSize, Height, IsRLE4, ErrMsg);
end;

function LazValidateDIBStreamEx(S: TStream; StartPos, StreamEnd, ExplicitPixelOffset: Int64;
  IsIcon: Boolean; out ErrMsg: string): Boolean;
var
  Hdr: array[0..123] of Byte;
  Avail, N: Int64;
  BiSize, Compression, ClrUsed: LongWord;
  RawW, RawH: LongInt;
  AbsH, EffH, MaxPal, PixelOffset, RleReadSize, PalCount: Int64;
  Planes, BitCount, CoreW, CoreH: Word;
begin
  Result := False;
  ErrMsg := '';
  if (S = nil) or (StartPos < 0) or (StreamEnd < StartPos) or (StreamEnd > S.Size) then
  begin
    ErrMsg := 'invalid DIB stream bounds';
    Exit;
  end;
  Avail := StreamEnd - StartPos;
  if Avail < 12 then
  begin
    ErrMsg := 'truncated DIB header';
    Exit;
  end;
  FillChar(Hdr, SizeOf(Hdr), 0);
  N := Avail;
  if N > SizeOf(Hdr) then
    N := SizeOf(Hdr);
  S.Position := StartPos;
  if S.Read(Hdr[0], Integer(N)) <> N then
  begin
    ErrMsg := 'short read on DIB header';
    Exit;
  end;

  BiSize := ReadLE32(Hdr, 0);
  if BiSize = 12 then
  begin
    CoreW := ReadLE16(Hdr, 4);
    CoreH := ReadLE16(Hdr, 6);
    Planes := ReadLE16(Hdr, 8);
    BitCount := ReadLE16(Hdr, 10);
    if IsIcon then
    begin
      if (CoreH < 2) or (CoreH mod 2 <> 0) then
      begin
        ErrMsg := 'invalid icon DIB height';
        Exit;
      end;
      EffH := CoreH div 2;
    end
    else
      EffH := CoreH;
    if (CoreW = 0) or (EffH = 0) or
       (CoreW > LAZ_MAX_IMAGE_DIM) or (EffH > LAZ_MAX_IMAGE_DIM) or
       (Int64(CoreW) * EffH > LAZ_MAX_IMAGE_PIXELS) then
    begin
      ErrMsg := 'DIB dimensions out of allowed range';
      Exit;
    end;
    if (Planes <> 1) or not (BitCount in [1, 4, 8, 24]) then
    begin
      ErrMsg := 'unsupported DIB core format';
      Exit;
    end;
    Result := True;
    Exit;
  end;

  if not ((BiSize = 40) or (BiSize = 52) or (BiSize = 56) or
          (BiSize = 64) or (BiSize = 108) or (BiSize = 124)) then
  begin
    ErrMsg := 'unsupported DIB header size';
    Exit;
  end;
  if (N < 40) or (Avail < Int64(BiSize)) then
  begin
    ErrMsg := 'truncated DIB info header';
    Exit;
  end;
  RawW := LongInt(ReadLE32(Hdr, 4));
  RawH := LongInt(ReadLE32(Hdr, 8));
  Planes := ReadLE16(Hdr, 12);
  BitCount := ReadLE16(Hdr, 14);
  Compression := ReadLE32(Hdr, 16);
  ClrUsed := ReadLE32(Hdr, 32);

  if (RawW <= 0) or (RawH = 0) or (RawH = Low(LongInt)) then
  begin
    ErrMsg := 'invalid DIB dimensions';
    Exit;
  end;
  AbsH := Abs(Int64(RawH));
  if IsIcon then
  begin
    if AbsH < 2 then
    begin
      ErrMsg := 'invalid icon DIB height';
      Exit;
    end;
    EffH := AbsH div 2;
  end
  else
    EffH := AbsH;
  if (Int64(RawW) > LAZ_MAX_IMAGE_DIM) or (EffH > LAZ_MAX_IMAGE_DIM) or
     (Int64(RawW) * EffH > LAZ_MAX_IMAGE_PIXELS) then
  begin
    ErrMsg := 'DIB dimensions exceed safety limit';
    Exit;
  end;
  if (Planes <> 1) or not (BitCount in [1, 4, 8, 16, 24, 32]) then
  begin
    ErrMsg := 'unsupported DIB bit depth or planes';
    Exit;
  end;
  if not (Compression in [0, 1, 2, 3]) then
  begin
    ErrMsg := 'unsupported DIB compression';
    Exit;
  end;
  if (Compression = 3) and not (BitCount in [16, 32]) then
  begin
    ErrMsg := 'unsupported DIB bitfields bit depth';
    Exit;
  end;
  if Compression = 3 then
  begin
    // Guard TLazReaderDIB.BitfieldsToFPColor: a $FFFFFFFF mask yields MaskSize=32,
    // causing `V := V shr 32` to wrap to `shr 0` on x86/x86_64 (100% CPU hang).
    if BiSize >= 108 then
    begin
      if N < 56 then
      begin
        ErrMsg := 'truncated DIB V4/V5 bitfields masks';
        Exit;
      end;
      if (ReadLE32(Hdr, 40) = $FFFFFFFF) or (ReadLE32(Hdr, 44) = $FFFFFFFF) or
         (ReadLE32(Hdr, 48) = $FFFFFFFF) or (ReadLE32(Hdr, 52) = $FFFFFFFF) then
      begin
        ErrMsg := 'invalid full-width DIB bitfields mask';
        Exit;
      end;
    end
    else
    begin
      if N < 52 then
      begin
        ErrMsg := 'truncated DIB bitfields masks';
        Exit;
      end;
      if (ReadLE32(Hdr, 40) = $FFFFFFFF) or (ReadLE32(Hdr, 44) = $FFFFFFFF) or
         (ReadLE32(Hdr, 48) = $FFFFFFFF) then
      begin
        ErrMsg := 'invalid full-width DIB bitfields mask';
        Exit;
      end;
    end;
  end;
  if (Compression = 1) and (BitCount <> 8) then
  begin
    ErrMsg := 'invalid DIB RLE8 bit depth';
    Exit;
  end;
  if (Compression = 2) and (BitCount <> 4) then
  begin
    ErrMsg := 'invalid DIB RLE4 bit depth';
    Exit;
  end;
  if ClrUsed > 65535 then
  begin
    ErrMsg := 'DIB color table count out of range';
    Exit;
  end;
  if ClrUsed > 0 then
  begin
    if BitCount <= 8 then
    begin
      MaxPal := Int64(1) shl BitCount;
      if Int64(ClrUsed) > MaxPal then
      begin
        ErrMsg := 'DIB biClrUsed exceeds bit depth palette size';
        Exit;
      end;
    end;
    if StartPos + Int64(BiSize) + Int64(ClrUsed) * 4 > StreamEnd then
    begin
      ErrMsg := 'DIB palette extends past end of stream';
      Exit;
    end;
  end;

  if (Compression = 1) or (Compression = 2) then
  begin
    if ExplicitPixelOffset >= 0 then
      PixelOffset := ExplicitPixelOffset
    else
    begin
      PalCount := ClrUsed;
      if PalCount = 0 then
        PalCount := Int64(1) shl BitCount;
      PixelOffset := StartPos + Int64(BiSize) + PalCount * 4;
    end;
    if (PixelOffset < StartPos + Int64(BiSize)) or (PixelOffset > StreamEnd) then
    begin
      ErrMsg := 'BMP RLE pixel offset out of range';
      Exit;
    end;
    if Compression = 2 then
      RleReadSize := ((Int64(4) * Int64(RawW) + 31) shr 5) shl 2
    else
      RleReadSize := ((Int64(RawW) + 3) shr 2) shl 2;
    if not LazValidateBMPRLEStreamRange(S, PixelOffset, StreamEnd, RleReadSize, EffH, Compression = 2, ErrMsg) then
      Exit;
  end;

  Result := True;
end;

function LazValidateDIBStream(S: TStream; StartPos, StreamEnd: Int64;
  IsIcon: Boolean; out ErrMsg: string): Boolean;
begin
  Result := LazValidateDIBStreamEx(S, StartPos, StreamEnd, -1, IsIcon, ErrMsg);
end;

function LazValidatePngChunks(S: TStream; StartOff, EndOff: Int64; out ErrMsg: string): Boolean;
var
  ChHdr: array[0..7] of Byte;
  Pos, Rem, ChunkLen: Int64;
begin
  Result := False;
  if (StartOff < 0) or (EndOff - StartOff < 33) then
  begin
    ErrMsg := 'invalid or truncated PNG IHDR';
    Exit;
  end;
  Pos := StartOff + 8;
  while Pos < EndOff do
  begin
    Rem := EndOff - Pos;
    if Rem < 12 then
    begin
      ErrMsg := 'truncated PNG chunk header or CRC';
      Exit;
    end;
    S.Position := Pos;
    if S.Read(ChHdr[0], 8) <> 8 then
    begin
      ErrMsg := 'short read on PNG chunk header';
      Exit;
    end;
    ChunkLen := Int64(ReadBE32(ChHdr, 0));
    if (ChunkLen > $7FFFFFFF) or (ChunkLen > Rem - 12) then
    begin
      ErrMsg := 'PNG chunk length exceeds stream length';
      Exit;
    end;
    if (ChHdr[4] = Ord('I')) and (ChHdr[5] = Ord('E')) and
       (ChHdr[6] = Ord('N')) and (ChHdr[7] = Ord('D')) then
    begin
      S.Position := StartOff;
      Result := True;
      Exit;
    end;
    Pos := Pos + 12 + ChunkLen;
  end;
  S.Position := StartOff;
  Result := True;
end;

function LazValidateIconStream(S: TStream; out ErrMsg: string): Boolean;
var
  Dir: array[0..5] of Byte;
  Entry: array[0..15] of Byte;
  PngHdr: array[0..23] of Byte;
  FileSize, EntryOff, EntryLen, EntryEnd: Int64;
  IdType, IdCount: Word;
  PW, PH: LongWord;
  I: Integer;
begin
  Result := False;
  ErrMsg := '';
  if S = nil then
  begin
    ErrMsg := 'null icon stream';
    Exit;
  end;
  FileSize := S.Size;
  if FileSize < 6 then
  begin
    ErrMsg := 'truncated ICO header';
    Exit;
  end;
  S.Position := 0;
  if S.Read(Dir[0], 6) <> 6 then
  begin
    ErrMsg := 'short read on ICO header';
    Exit;
  end;
  IdType := ReadLE16(Dir, 2);
  IdCount := ReadLE16(Dir, 4);
  if (IdType <> 1) and (IdType <> 2) then
  begin
    ErrMsg := 'invalid ICO type';
    Exit;
  end;
  if IdCount > 1024 then
  begin
    ErrMsg := 'ICO image count exceeds limit';
    Exit;
  end;
  if Int64(6) + Int64(IdCount) * 16 > FileSize then
  begin
    ErrMsg := 'ICO directory extends past end of stream';
    Exit;
  end;
  for I := 0 to Integer(IdCount) - 1 do
  begin
    S.Position := Int64(6) + Int64(I) * 16;
    if S.Read(Entry[0], 16) <> 16 then
    begin
      ErrMsg := 'short read on ICO directory entry';
      Exit;
    end;
    EntryLen := Int64(ReadLE32(Entry, 8));
    EntryOff := Int64(ReadLE32(Entry, 12));
    EntryEnd := EntryOff + EntryLen;
    if (EntryLen < 12) or (EntryOff < Int64(6) + Int64(IdCount) * 16) or (EntryEnd > FileSize) then
    begin
      ErrMsg := 'ICO entry bounds out of range';
      Exit;
    end;
    FillChar(PngHdr, SizeOf(PngHdr), 0);
    S.Position := EntryOff;
    if S.Read(PngHdr[0], 8) <> 8 then
    begin
      ErrMsg := 'short read on ICO entry header';
      Exit;
    end;
    if (PngHdr[0] = $89) and (PngHdr[1] = $50) and (PngHdr[2] = $4E) and (PngHdr[3] = $47) and
       (PngHdr[4] = $0D) and (PngHdr[5] = $0A) and (PngHdr[6] = $1A) and (PngHdr[7] = $0A) then
    begin
      if EntryLen < 24 then
      begin
        ErrMsg := 'truncated PNG inside ICO';
        Exit;
      end;
      S.Position := EntryOff;
      if (S.Read(PngHdr[0], 24) <> 24) or
         (PngHdr[12] <> Ord('I')) or (PngHdr[13] <> Ord('H')) or
         (PngHdr[14] <> Ord('D')) or (PngHdr[15] <> Ord('R')) then
      begin
        ErrMsg := 'invalid PNG IHDR inside ICO';
        Exit;
      end;
      PW := ReadBE32(PngHdr, 16);
      PH := ReadBE32(PngHdr, 20);
      if (PW = 0) or (PH = 0) or
         (PW > LAZ_MAX_IMAGE_DIM) or (PH > LAZ_MAX_IMAGE_DIM) or
         (Int64(PW) * Int64(PH) > LAZ_MAX_IMAGE_PIXELS) then
      begin
        ErrMsg := 'PNG dimensions inside ICO exceed safety limit';
        Exit;
      end;
      if not LazValidatePngChunks(S, EntryOff, EntryEnd, ErrMsg) then
        Exit;
    end
    else if not LazValidateDIBStreamEx(S, EntryOff, EntryEnd, -1, True, ErrMsg) then
      Exit;
  end;
  S.Position := 0;
  Result := True;
end;

function LazValidateIcnsStream(S: TStream; out ErrMsg: string): Boolean;
const
  ICNS_MAX_RLE_BYTES = 16 * 1024 * 1024;
type
  TIcnsElemKind = (iekUnknown, iekRaw, iekRLE, iekMask, iekAlpha);
var
  Hdr, ElemHdr: array[0..7] of Byte;
  Tag: string[4];
  FileSize, ResSize, Pos, ElemSize, DataSize: Int64;
  W, H, Depth: Integer;
  Kind: TIcnsElemKind;
  IsThumb: Boolean;
  ImgCount: Integer;
  CalcSize, PixelCount, DstPos, SrcPos, RunLen: Int64;
  Comp: Integer;
  Buf: array of Byte;
  B: Byte;
begin
  Result := False;
  ErrMsg := '';
  if S = nil then
  begin
    ErrMsg := 'null ICNS stream';
    Exit;
  end;
  FileSize := S.Size;
  if FileSize < 8 then
  begin
    ErrMsg := 'truncated ICNS header';
    Exit;
  end;
  S.Position := 0;
  if S.Read(Hdr[0], 8) <> 8 then
  begin
    ErrMsg := 'short read on ICNS header';
    Exit;
  end;
  if (Hdr[0] <> Ord('i')) or (Hdr[1] <> Ord('c')) or (Hdr[2] <> Ord('n')) or (Hdr[3] <> Ord('s')) then
  begin
    ErrMsg := 'invalid ICNS signature';
    Exit;
  end;
  ResSize := Int64(ReadBE32(Hdr, 4));
  if (ResSize < 8) or (ResSize > FileSize) then
  begin
    ErrMsg := 'ICNS resource size out of range';
    Exit;
  end;

  Pos := 8;
  ImgCount := 0;
  while Pos < ResSize do
  begin
    if ResSize - Pos < 8 then
    begin
      ErrMsg := 'truncated ICNS element header';
      Exit;
    end;
    S.Position := Pos;
    if S.Read(ElemHdr[0], 8) <> 8 then
    begin
      ErrMsg := 'short read on ICNS element header';
      Exit;
    end;
    SetLength(Tag, 4);
    Tag[1] := Chr(ElemHdr[0]);
    Tag[2] := Chr(ElemHdr[1]);
    Tag[3] := Chr(ElemHdr[2]);
    Tag[4] := Chr(ElemHdr[3]);
    ElemSize := Int64(ReadBE32(ElemHdr, 4));
    if (ElemSize < 8) or (Pos + ElemSize > ResSize) then
    begin
      ErrMsg := 'ICNS element size out of range';
      Exit;
    end;
    DataSize := ElemSize - 8;

    W := 0; H := 0; Depth := 0; Kind := iekUnknown; IsThumb := False;
    if Tag = 'icm4' then begin W := 16;  H := 12;  Depth := 4;  Kind := iekRaw; end
    else if Tag = 'icm8' then begin W := 16;  H := 12;  Depth := 8;  Kind := iekRaw; end
    else if Tag = 'ics4' then begin W := 16;  H := 16;  Depth := 4;  Kind := iekRaw; end
    else if Tag = 'ics8' then begin W := 16;  H := 16;  Depth := 8;  Kind := iekRaw; end
    else if Tag = 'is32' then begin W := 16;  H := 16;  Depth := 32; Kind := iekRLE; end
    else if Tag = 'icl4' then begin W := 32;  H := 32;  Depth := 4;  Kind := iekRaw; end
    else if Tag = 'icl8' then begin W := 32;  H := 32;  Depth := 8;  Kind := iekRaw; end
    else if Tag = 'il32' then begin W := 32;  H := 32;  Depth := 32; Kind := iekRLE; end
    else if Tag = 'ich4' then begin W := 48;  H := 48;  Depth := 4;  Kind := iekRaw; end
    else if Tag = 'ich8' then begin W := 48;  H := 48;  Depth := 8;  Kind := iekRaw; end
    else if Tag = 'ih32' then begin W := 48;  H := 48;  Depth := 32; Kind := iekRLE; end
    else if Tag = 'it32' then begin W := 128; H := 128; Depth := 32; Kind := iekRLE; IsThumb := True; end
    else if Tag = 'icm#' then begin W := 16;  H := 12;  Depth := 1;  Kind := iekMask; end
    else if Tag = 'ics#' then begin W := 16;  H := 16;  Depth := 1;  Kind := iekMask; end
    else if Tag = 's8mk' then begin W := 16;  H := 16;  Depth := 8;  Kind := iekMask; end
    else if Tag = 'ICN#' then begin W := 32;  H := 32;  Depth := 1;  Kind := iekMask; end
    else if Tag = 'l8mk' then begin W := 32;  H := 32;  Depth := 8;  Kind := iekMask; end
    else if Tag = 'ich#' then begin W := 48;  H := 48;  Depth := 1;  Kind := iekMask; end
    else if Tag = 'h8mk' then begin W := 48;  H := 48;  Depth := 8;  Kind := iekMask; end
    else if Tag = 't8mk' then begin W := 128; H := 128; Depth := 8;  Kind := iekMask; end
    else if Tag = 'ic08' then begin W := 256; H := 256; Depth := 32; Kind := iekAlpha; end
    else if Tag = 'ic09' then begin W := 512; H := 512; Depth := 32; Kind := iekAlpha; end;

    case Kind of
      iekUnknown:
        begin
          ErrMsg := 'unsupported ICNS element type';
          Exit;
        end;
      iekRaw, iekMask:
        begin
          if Kind = iekRaw then
            Inc(ImgCount);
          CalcSize := (Int64(W) * Int64(H) * Int64(Depth)) shr 3;
          if DataSize < CalcSize then
          begin
            ErrMsg := 'truncated ICNS raw/mask element';
            Exit;
          end;
        end;
      iekAlpha:
        Inc(ImgCount);
      iekRLE:
        begin
          Inc(ImgCount);
          if DataSize > ICNS_MAX_RLE_BYTES then
          begin
            ErrMsg := 'ICNS RLE element exceeds size limit';
            Exit;
          end;
          if IsThumb and (DataSize < 4) then
          begin
            ErrMsg := 'truncated ICNS it32 element';
            Exit;
          end;
          Buf := nil;
          SetLength(Buf, DataSize);
          if DataSize > 0 then
          begin
            S.Position := Pos + 8;
            if S.Read(Buf[0], Integer(DataSize)) <> DataSize then
            begin
              ErrMsg := 'short read on ICNS RLE data';
              Exit;
            end;
          end;
          if IsThumb then
            SrcPos := 4
          else
            SrcPos := 0;
          PixelCount := Int64(W) * Int64(H);
          for Comp := 0 to 2 do
          begin
            DstPos := 0;
            while DstPos < PixelCount do
            begin
              if SrcPos >= DataSize then
              begin
                ErrMsg := 'truncated ICNS RLE stream';
                Exit;
              end;
              B := Buf[SrcPos];
              Inc(SrcPos);
              if (B and $80) = 0 then
              begin
                RunLen := Int64(B) + 1;
                if (SrcPos + RunLen > DataSize) or (DstPos + RunLen > PixelCount) then
                begin
                  ErrMsg := 'ICNS RLE literal run out of bounds';
                  Exit;
                end;
                Inc(SrcPos, RunLen);
                Inc(DstPos, RunLen);
              end
              else
              begin
                // Match TLazReaderIcnsPart.DoReadRLE: l := l - 126; for j := 0 to l do
                RunLen := Int64(B - 126) + 1;
                if (SrcPos >= DataSize) or (DstPos + RunLen > PixelCount) then
                begin
                  ErrMsg := 'ICNS RLE repeat run out of bounds';
                  Exit;
                end;
                Inc(SrcPos);
                Inc(DstPos, RunLen);
              end;
            end;
          end;
        end;
    end;

    Inc(Pos, ElemSize);
  end;

  if ImgCount = 0 then
  begin
    ErrMsg := 'ICNS contains no image elements';
    Exit;
  end;

  S.Position := 0;
  Result := True;
end;

function LazValidateTiffStream(S: TStream; StartOff, FileSize: Int64; out ErrMsg: string): Boolean;
  function TiffU16(const B: array of Byte; Off: Integer; BigEnd: Boolean): Word; inline;
  begin
    if BigEnd then
      Result := (Word(B[Off]) shl 8) or Word(B[Off + 1])
    else
      Result := ReadLE16(B, Off);
  end;
  function TiffU32(const B: array of Byte; Off: Integer; BigEnd: Boolean): LongWord; inline;
  begin
    if BigEnd then
      Result := ReadBE32(B, Off)
    else
      Result := ReadLE32(B, Off);
  end;
  function TiffU64(const B: array of Byte; Off: Integer; BigEnd: Boolean): QWord; inline;
  begin
    if BigEnd then
      Result := (QWord(ReadBE32(B, Off)) shl 32) or QWord(ReadBE32(B, Off + 4))
    else
      Result := (QWord(ReadLE32(B, Off + 4)) shl 32) or QWord(ReadLE32(B, Off));
  end;
  function TiffElemSize(Typ: Word; BigTiff: Boolean): QWord;
  begin
    case Typ of
      1, 2, 6, 7: Result := 1;
      3, 8:       Result := 2;
      4, 9, 11:   Result := 4;
      5, 10, 12:  Result := 8;
      16, 17, 18: if BigTiff then Result := 8 else Result := 0;
    else
      Result := 0;
    end;
  end;
var
  Hdr: array[0..15] of Byte;
  Ent: array[0..19] of Byte;
  CntBuf: array[0..7] of Byte;
  BpsBuf: array[0..15] of Byte;
  BigEnd, BigTiff: Boolean;
  RelSize, IfdOff, EntryCount, EntryPos, MaxInline, ElemSz, ByteCnt, ValOff, NextOff: QWord;
  Width, Height, RowsPerStrip, TileW, TileH, SamplesPerPixel: QWord;
  StripOffCnt, StripByteCnt, TileOffCnt, TileByteCnt, BpsCnt, ColorMapCnt: QWord;
  StripOffType, TileOffType, Photometric, SampleFormat, BpsMax: Word;
  HasBps, HasColorMap, BpsBad: Boolean;
  IfdIter, NumEntries, EntSize, ValFieldOff, I, J, BpsRead: Integer;
  Tag, Typ: Word;
  ValU64, ChunkCount, TilesX, TilesY, ExpectedCmap: QWord;
  Visited: array[0..63] of QWord;
begin
  Result := False;
  ErrMsg := '';
  if (S = nil) or (StartOff < 0) or (FileSize < StartOff + 8) then
  begin
    ErrMsg := 'truncated TIFF header';
    Exit;
  end;
  RelSize := QWord(FileSize - StartOff);
  S.Position := StartOff;
  if S.Read(Hdr[0], 8) <> 8 then
  begin
    ErrMsg := 'short read on TIFF header';
    Exit;
  end;
  if (Hdr[0] = Ord('I')) and (Hdr[1] = Ord('I')) then
    BigEnd := False
  else if (Hdr[0] = Ord('M')) and (Hdr[1] = Ord('M')) then
    BigEnd := True
  else
  begin
    ErrMsg := 'invalid TIFF byte order';
    Exit;
  end;

  Tag := TiffU16(Hdr, 2, BigEnd);
  if Tag = 42 then
  begin
    BigTiff := False;
    MaxInline := 4;
    EntSize := 12;
    IfdOff := TiffU32(Hdr, 4, BigEnd);
  end
  else if Tag = 43 then
  begin
    BigTiff := True;
    MaxInline := 8;
    EntSize := 20;
    if RelSize < 16 then
    begin
      ErrMsg := 'truncated BigTIFF header';
      Exit;
    end;
    if S.Read(Hdr[8], 8) <> 8 then
    begin
      ErrMsg := 'short read on BigTIFF header';
      Exit;
    end;
    if (TiffU16(Hdr, 4, BigEnd) <> 8) or (TiffU16(Hdr, 6, BigEnd) <> 0) then
    begin
      ErrMsg := 'invalid BigTIFF offset size';
      Exit;
    end;
    IfdOff := TiffU64(Hdr, 8, BigEnd);
  end
  else
  begin
    ErrMsg := 'invalid TIFF version';
    Exit;
  end;

  if (IfdOff = 0) or (IfdOff >= RelSize) then
  begin
    ErrMsg := 'TIFF IFD offset out of range';
    Exit;
  end;

  IfdIter := 0;
  FillChar(Visited, SizeOf(Visited), 0);
  while IfdOff <> 0 do
  begin
    if IfdIter >= 64 then
    begin
      ErrMsg := 'too many TIFF IFDs';
      Exit;
    end;
    for J := 0 to IfdIter - 1 do
      if Visited[J] = IfdOff then
      begin
        ErrMsg := 'cyclic TIFF IFD chain';
        Exit;
      end;
    Visited[IfdIter] := IfdOff;
    Inc(IfdIter);

    if BigTiff then
    begin
      if (IfdOff > RelSize) or (RelSize - IfdOff < 8) then
      begin
        ErrMsg := 'truncated BigTIFF IFD count';
        Exit;
      end;
      S.Position := StartOff + Int64(IfdOff);
      if S.Read(CntBuf[0], 8) <> 8 then
      begin
        ErrMsg := 'short read on BigTIFF IFD count';
        Exit;
      end;
      ValU64 := TiffU64(CntBuf, 0, BigEnd);
      EntryPos := IfdOff + 8;
    end
    else
    begin
      if (IfdOff > RelSize) or (RelSize - IfdOff < 2) then
      begin
        ErrMsg := 'truncated TIFF IFD count';
        Exit;
      end;
      S.Position := StartOff + Int64(IfdOff);
      if S.Read(CntBuf[0], 2) <> 2 then
      begin
        ErrMsg := 'short read on TIFF IFD count';
        Exit;
      end;
      ValU64 := TiffU16(CntBuf, 0, BigEnd);
      EntryPos := IfdOff + 2;
    end;

    if (ValU64 = 0) or (ValU64 > 1024) then
    begin
      ErrMsg := 'invalid TIFF IFD entry count';
      Exit;
    end;
    NumEntries := Integer(ValU64);
    if (EntryPos > RelSize) or (QWord(NumEntries) * QWord(EntSize) + MaxInline > RelSize - EntryPos) then
    begin
      ErrMsg := 'truncated TIFF IFD directory';
      Exit;
    end;

    Width := 0;
    Height := 0;
    RowsPerStrip := 0;
    TileW := 0;
    TileH := 0;
    SamplesPerPixel := 1;
    StripOffCnt := 0;
    StripByteCnt := 0;
    TileOffCnt := 0;
    TileByteCnt := 0;
    StripOffType := 0;
    TileOffType := 0;
    BpsCnt := 0;
    ColorMapCnt := 0;
    Photometric := 0;
    SampleFormat := 1;
    BpsMax := 0;
    HasBps := False;
    HasColorMap := False;
    BpsBad := False;

    for I := 0 to NumEntries - 1 do
    begin
      S.Position := StartOff + Int64(EntryPos + QWord(I) * QWord(EntSize));
      if S.Read(Ent[0], EntSize) <> EntSize then
      begin
        ErrMsg := 'short read on TIFF IFD entry';
        Exit;
      end;
      Tag := TiffU16(Ent, 0, BigEnd);
      Typ := TiffU16(Ent, 2, BigEnd);
      if BigTiff then
      begin
        ValFieldOff := 12;
        EntryCount := TiffU64(Ent, 4, BigEnd);
        ValOff := TiffU64(Ent, 12, BigEnd);
      end
      else
      begin
        ValFieldOff := 8;
        EntryCount := TiffU32(Ent, 4, BigEnd);
        ValOff := TiffU32(Ent, 8, BigEnd);
      end;

      ElemSz := TiffElemSize(Typ, BigTiff);
      if ElemSz = 0 then
      begin
        ErrMsg := 'invalid TIFF entry type';
        Exit;
      end;
      // Guard fpc#42269: EntryCount * ElemSize wraparound / oversized allocation
      if (EntryCount > 0) and (EntryCount > (High(QWord) div ElemSz)) then
      begin
        ErrMsg := 'TIFF entry count overflow';
        Exit;
      end;
      ByteCnt := EntryCount * ElemSz;
      if ByteCnt > 64 * 1024 * 1024 then
      begin
        ErrMsg := 'TIFF tag payload exceeds 64 MiB limit';
        Exit;
      end;
      if ByteCnt > MaxInline then
      begin
        if (ValOff >= RelSize) or (ByteCnt > RelSize - ValOff) then
        begin
          ErrMsg := 'TIFF tag payload exceeds stream length';
          Exit;
        end;
      end;
      // Guard fpc#42267: ASCII tag EntryCount=0 causes SetLength(Result, -1)
      if (Typ = 2) and (EntryCount = 0) then
      begin
        ErrMsg := 'TIFF ASCII tag has zero length';
        Exit;
      end;

      // Helper scalar decode for 1-value SHORT/LONG/LONG8 tags
      ValU64 := 0;
      if EntryCount = 1 then
      begin
        if Typ = 3 then
          ValU64 := TiffU16(Ent, ValFieldOff, BigEnd)
        else if Typ = 4 then
          ValU64 := TiffU32(Ent, ValFieldOff, BigEnd)
        else if BigTiff and (Typ in [16, 17, 18]) then
          ValU64 := ValOff;
      end;

      case Tag of
        256: Width := ValU64;
        257: Height := ValU64;
        258: begin
               HasBps := True;
               BpsCnt := EntryCount;
               if Typ <> 3 then BpsBad := True
               else if (EntryCount = 1) then
                 BpsMax := Word(ValU64)
               else if (EntryCount > 0) and (EntryCount <= 8) then
               begin
                 FillChar(BpsBuf, SizeOf(BpsBuf), 0);
                 BpsRead := Integer(EntryCount * 2);
                 if ByteCnt <= MaxInline then
                   Move(Ent[ValFieldOff], BpsBuf[0], BpsRead)
                 else
                 begin
                   S.Position := StartOff + Int64(ValOff);
                   if S.Read(BpsBuf[0], BpsRead) <> BpsRead then
                   begin
                     ErrMsg := 'truncated TIFF BitsPerSample';
                     Exit;
                   end;
                 end;
                 for J := 0 to Integer(EntryCount) - 1 do
                   if TiffU16(BpsBuf, J * 2, BigEnd) > BpsMax then
                     BpsMax := TiffU16(BpsBuf, J * 2, BigEnd);
               end;
             end;
        262: Photometric := Word(ValU64);
        273: begin StripOffCnt := EntryCount; StripOffType := Typ; end;
        277: if EntryCount = 1 then SamplesPerPixel := ValU64;
        278: RowsPerStrip := ValU64;
        279: StripByteCnt := EntryCount;
        320: begin HasColorMap := True; ColorMapCnt := EntryCount; end;
        322: TileW := ValU64;
        323: TileH := ValU64;
        324: begin TileOffCnt := EntryCount; TileOffType := Typ; end;
        325: TileByteCnt := EntryCount;
        339: if (EntryCount >= 1) and (Typ = 3) then
               SampleFormat := TiffU16(Ent, ValFieldOff, BigEnd);
      end;
    end;

    // Validate IFD dimensions & chunk structure (guards fpc#42266 and OOMs)
    if (Width = 0) or (Height = 0) or
       (Width > LAZ_MAX_IMAGE_DIM) or (Height > LAZ_MAX_IMAGE_DIM) or
       (Width * Height > LAZ_MAX_IMAGE_PIXELS) then
    begin
      ErrMsg := 'TIFF dimensions exceed safety limit';
      Exit;
    end;
    if (not HasBps) or BpsBad or (SamplesPerPixel = 0) or (BpsCnt <> SamplesPerPixel) then
    begin
      ErrMsg := 'TIFF BitsPerSample does not match SamplesPerPixel';
      Exit;
    end;
    if Photometric = 3 then
    begin
      if (SampleFormat = 3) or (BpsMax = 0) or (BpsMax > 16) then
      begin
        ErrMsg := 'unsupported TIFF floating-point or >16-bit palette';
        Exit;
      end;
      ExpectedCmap := (QWord(1) shl BpsMax) * 3;
      if (not HasColorMap) or (ColorMapCnt <> ExpectedCmap) then
      begin
        ErrMsg := 'TIFF ColorMap size mismatch';
        Exit;
      end;
    end;

    if TileW > 0 then
    begin
      if (TileH = 0) then
      begin
        ErrMsg := 'TIFF missing TileLength';
        Exit;
      end;
      TilesX := (Width + TileW - 1) div TileW;
      TilesY := (Height + TileH - 1) div TileH;
      if (TilesX > 0) and (TilesY > (High(QWord) div TilesX)) then
      begin
        ErrMsg := 'TIFF tile count overflow';
        Exit;
      end;
      ChunkCount := TilesX * TilesY;
      if (TileOffCnt < ChunkCount) or (TileByteCnt < ChunkCount) then
      begin
        ErrMsg := 'TIFF tile offset/bytecount mismatch';
        Exit;
      end;
      if BigTiff and (ChunkCount >= 2) and (TileOffType in [3, 4]) then
      begin
        ErrMsg := 'unsupported BigTIFF non-64-bit TileOffsets';
        Exit;
      end;
    end
    else
    begin
      if RowsPerStrip = 0 then
      begin
        ErrMsg := 'TIFF missing RowsPerStrip';
        Exit;
      end;
      ChunkCount := ((Height - 1) div RowsPerStrip) + 1;
      if (StripOffCnt < ChunkCount) or (StripByteCnt < ChunkCount) then
      begin
        ErrMsg := 'TIFF strip offset/bytecount mismatch';
        Exit;
      end;
      if BigTiff and (ChunkCount >= 2) and (StripOffType in [3, 4]) then
      begin
        ErrMsg := 'unsupported BigTIFF non-64-bit StripOffsets';
        Exit;
      end;
    end;

    S.Position := StartOff + Int64(EntryPos + QWord(NumEntries) * QWord(EntSize));
    if BigTiff then
    begin
      if S.Read(CntBuf[0], 8) <> 8 then
      begin
        ErrMsg := 'short read on next BigTIFF IFD offset';
        Exit;
      end;
      NextOff := TiffU64(CntBuf, 0, BigEnd);
    end
    else
    begin
      if S.Read(CntBuf[0], 4) <> 4 then
      begin
        ErrMsg := 'short read on next TIFF IFD offset';
        Exit;
      end;
      NextOff := TiffU32(CntBuf, 0, BigEnd);
    end;
    if NextOff >= RelSize then
    begin
      ErrMsg := 'TIFF next IFD offset out of range';
      Exit;
    end;
    IfdOff := NextOff;
  end;

  S.Position := StartOff;
  Result := True;
end;

function LazValidateXpmStream(S: TStream; StartOff, FileSize: Int64; out ErrMsg: string): Boolean;
const
  LAZ_MAX_XPM_CPP = 256;
var
  RelSize: Int64;
  Src: AnsiString;
  SrcLen, SrcPos: Integer;
  LS, LE, ReadPos, I, ColorStart, ColorEnd, HexLen: Integer;
  W, H, ColorCount, Cpp, XHot, YHot: Int64;
  KeyStr: string;
  SeenKeys: TStringList;

  function ReadNextLine(out LineStart, LineEnd: Integer): Boolean;
  begin
    Result := False;
    while SrcPos <= SrcLen do
    begin
      case Src[SrcPos] of
        '/':
          begin
            if (SrcPos < SrcLen) and (Src[SrcPos + 1] = '*') then
            begin
              Inc(SrcPos, 2);
              while SrcPos < SrcLen do
              begin
                if (Src[SrcPos] = '*') and (Src[SrcPos + 1] = '/') then
                begin
                  Inc(SrcPos, 2);
                  Break;
                end;
                Inc(SrcPos);
              end;
            end else
            begin
              ErrMsg := 'invalid XPM syntax';
              Exit;
            end;
          end;
        '"':
          begin
            Inc(SrcPos);
            LineStart := SrcPos;
            while SrcPos < SrcLen do
            begin
              if (Src[SrcPos] = '"') and (Src[SrcPos - 1] <> '\') then
              begin
                LineEnd := SrcPos;
                Inc(SrcPos);
                Exit(True);
              end;
              Inc(SrcPos);
            end;
            ErrMsg := 'unterminated XPM string';
            Exit;
          end;
      else
        Inc(SrcPos);
      end;
    end;
    ErrMsg := 'unexpected end of XPM stream';
  end;

  function ReadNumber(var Pos: Integer; LineEnd: Integer; Required: Boolean; out Val: Int64): Boolean;
  var
    Digit: Int64;
  begin
    Result := False;
    Val := 0;
    while (Pos < LineEnd) and (Src[Pos] in [' ', #9]) do
      Inc(Pos);
    if (Pos < LineEnd) and (Src[Pos] in ['0'..'9']) then
    begin
      repeat
        Digit := Ord(Src[Pos]) - Ord('0');
        if Val > (High(Integer) - Digit) div 10 then
        begin
          ErrMsg := 'XPM header number overflow';
          Exit;
        end;
        Val := Val * 10 + Digit;
        Inc(Pos);
      until (Pos >= LineEnd) or not (Src[Pos] in ['0'..'9']);
      Result := True;
    end
    else if Required then
      ErrMsg := 'XPM header number expected'
    else
      Result := True;
  end;

begin
  Result := False;
  ErrMsg := '';
  RelSize := FileSize - StartOff;
  if (S = nil) or (StartOff < 0) or (RelSize < 9) or (RelSize > LAZ_MAX_IMAGE_FILE_BYTES) then
  begin
    ErrMsg := 'invalid XPM stream bounds';
    Exit;
  end;
  SetLength(Src, Integer(RelSize));
  S.Position := StartOff;
  if S.Read(Src[1], Integer(RelSize)) <> Integer(RelSize) then
  begin
    ErrMsg := 'short read on XPM stream';
    Exit;
  end;
  S.Position := StartOff;
  SrcLen := Length(Src);
  SrcPos := 1;

  if not ReadNextLine(LS, LE) then Exit;
  ReadPos := LS;
  if not ReadNumber(ReadPos, LE, True, W) then Exit;
  if not ReadNumber(ReadPos, LE, True, H) then Exit;
  if not ReadNumber(ReadPos, LE, True, ColorCount) then Exit;
  if not ReadNumber(ReadPos, LE, True, Cpp) then Exit;
  if not ReadNumber(ReadPos, LE, False, XHot) then Exit;
  if not ReadNumber(ReadPos, LE, XHot <> 0, YHot) then Exit;

  if (W <= 0) or (H <= 0) or
     (W > LAZ_MAX_IMAGE_DIM) or (H > LAZ_MAX_IMAGE_DIM) or
     (W * H > LAZ_MAX_IMAGE_PIXELS) then
  begin
    ErrMsg := 'XPM dimensions exceed safety limit';
    Exit;
  end;
  if (ColorCount < 1) or (ColorCount > SrcLen) then
  begin
    ErrMsg := 'invalid XPM color count';
    Exit;
  end;
  if (Cpp < 1) or (Cpp > SrcLen) or (Cpp > LAZ_MAX_XPM_CPP) then
  begin
    ErrMsg := 'invalid XPM chars per pixel';
    Exit;
  end;

  SeenKeys := nil;
  try
    if ColorCount <= 4096 then
    begin
      SeenKeys := TStringList.Create;
      SeenKeys.CaseSensitive := True;
      SeenKeys.Duplicates := dupError;
      SeenKeys.Sorted := True;
    end;
    for I := 1 to Integer(ColorCount) do
    begin
      if not ReadNextLine(LS, LE) then Exit;
      if LE - LS < Integer(Cpp) then
      begin
        ErrMsg := 'XPM palette line too short';
        Exit;
      end;
      if SeenKeys <> nil then
      begin
        KeyStr := Copy(Src, LS, Integer(Cpp));
        if SeenKeys.IndexOf(KeyStr) >= 0 then
        begin
          ErrMsg := 'duplicate XPM palette symbol';
          Exit;
        end;
        SeenKeys.Add(KeyStr);
      end;
      ReadPos := LS + Integer(Cpp);
      while (ReadPos < LE) and (Src[ReadPos] in [' ', #9]) do
        Inc(ReadPos);
      if (ReadPos >= LE) or not (Src[ReadPos] in ['c', 's']) then
      begin
        ErrMsg := 'invalid XPM palette key';
        Exit;
      end;
      Inc(ReadPos);
      while (ReadPos < LE) and (Src[ReadPos] in [' ', #9]) do
        Inc(ReadPos);
      if ReadPos >= LE then
      begin
        ErrMsg := 'missing XPM palette color';
        Exit;
      end;
      if Src[ReadPos] = '#' then
      begin
        Inc(ReadPos);
        ColorStart := ReadPos;
        while (ReadPos < LE) and (Src[ReadPos] in ['0'..'9', 'A'..'F', 'a'..'f']) do
          Inc(ReadPos);
        ColorEnd := ReadPos;
        HexLen := ColorEnd - ColorStart;
        if not (HexLen in [3, 6, 9, 12]) then
        begin
          ErrMsg := 'invalid XPM hex color';
          Exit;
        end;
      end;
    end;
  finally
    SeenKeys.Free;
  end;

  for I := 1 to Integer(H) do
  begin
    if not ReadNextLine(LS, LE) then Exit;
    if Cpp * W > Int64(LE - LS) then
    begin
      ErrMsg := 'XPM pixel line too short';
      Exit;
    end;
  end;

  Result := True;
end;

function LazValidateImageStream(S: TStream; out ErrMsg: string): Boolean;
var
  Hdr: array[0..127] of Byte;
  N: Integer;
  FileSize, ExplicitOff: Int64;
  BfOffBits, PW, PH: LongWord;
begin
  Result := False;
  ErrMsg := '';
  if S = nil then
  begin
    ErrMsg := 'null stream';
    Exit;
  end;
  FileSize := S.Size;
  if FileSize <= 0 then
  begin
    ErrMsg := 'empty image file';
    Exit;
  end;
  if FileSize > LAZ_MAX_IMAGE_FILE_BYTES then
  begin
    ErrMsg := 'image file exceeds 128 MiB limit';
    Exit;
  end;
  FillChar(Hdr, SizeOf(Hdr), 0);
  S.Position := 0;
  N := S.Read(Hdr[0], SizeOf(Hdr));
  S.Position := 0;

  // Dispatch strictly by magic bytes (ignore spoofed file extensions).
  if (N >= 2) and (Hdr[0] = Ord('B')) and (Hdr[1] = Ord('M')) then
  begin
    if (N < 26) or (FileSize < 26) then
    begin
      ErrMsg := 'truncated BMP header';
      Exit;
    end;
    BfOffBits := ReadLE32(Hdr, 10);
    if (BfOffBits > 0) and (Int64(BfOffBits) > FileSize) then
    begin
      ErrMsg := 'BMP pixel offset exceeds file size';
      Exit;
    end;
    if BfOffBits > 0 then
      ExplicitOff := Int64(BfOffBits)
    else
      ExplicitOff := -1;
    if not LazValidateDIBStreamEx(S, 14, FileSize, ExplicitOff, False, ErrMsg) then
      Exit;
  end
  else if (N >= 4) and (Hdr[0] = 0) and (Hdr[1] = 0) and
          ((Hdr[2] = 1) or (Hdr[2] = 2)) and (Hdr[3] = 0) then
  begin
    if not LazValidateIconStream(S, ErrMsg) then
      Exit;
  end
  else if (N >= 4) and
          (Hdr[0] = Ord('i')) and (Hdr[1] = Ord('c')) and
          (Hdr[2] = Ord('n')) and (Hdr[3] = Ord('s')) then
  begin
    if not LazValidateIcnsStream(S, ErrMsg) then
      Exit;
  end
  else if (N >= 8) and
          (Hdr[0] = $89) and (Hdr[1] = $50) and (Hdr[2] = $4E) and (Hdr[3] = $47) and
          (Hdr[4] = $0D) and (Hdr[5] = $0A) and (Hdr[6] = $1A) and (Hdr[7] = $0A) then
  begin
    if (N < 33) or (FileSize < 33) or
       (ReadBE32(Hdr, 8) <> 13) or
       (Hdr[12] <> Ord('I')) or (Hdr[13] <> Ord('H')) or
       (Hdr[14] <> Ord('D')) or (Hdr[15] <> Ord('R')) then
    begin
      ErrMsg := 'invalid or truncated PNG IHDR';
      Exit;
    end;
    PW := ReadBE32(Hdr, 16);
    PH := ReadBE32(Hdr, 20);
    if (PW = 0) or (PH = 0) or
       (PW > LAZ_MAX_IMAGE_DIM) or (PH > LAZ_MAX_IMAGE_DIM) or
       (Int64(PW) * Int64(PH) > LAZ_MAX_IMAGE_PIXELS) then
    begin
      ErrMsg := 'PNG dimensions exceed safety limit';
      Exit;
    end;
    if not LazValidatePngChunks(S, 0, FileSize, ErrMsg) then
      Exit;
  end
  else if (N >= 6) and
          (Hdr[0] = Ord('G')) and (Hdr[1] = Ord('I')) and (Hdr[2] = Ord('F')) and
          (Hdr[3] = Ord('8')) and ((Hdr[4] = Ord('7')) or (Hdr[4] = Ord('9'))) and
          (Hdr[5] = Ord('a')) then
  begin
    if not LazValidateGIFStream(S, ErrMsg) then
      Exit;
  end
  else if (N >= 3) and
          (Hdr[0] = Ord('P')) and (Hdr[1] >= Ord('1')) and (Hdr[1] <= Ord('7')) and
          ((Hdr[2] = 9) or (Hdr[2] = 10) or (Hdr[2] = 13) or (Hdr[2] = 32)) then
  begin
    if not LazValidatePNMStream(S, ErrMsg) then
      Exit;
  end
  else if (N >= 4) and
          (((Hdr[0] = Ord('I')) and (Hdr[1] = Ord('I')) and
            (((Hdr[2] = 42) or (Hdr[2] = 43)) and (Hdr[3] = 0))) or
           ((Hdr[0] = Ord('M')) and (Hdr[1] = Ord('M')) and
            ((Hdr[2] = 0) and ((Hdr[3] = 42) or (Hdr[3] = 43))))) then
  begin
    if not LazValidateTiffStream(S, 0, FileSize, ErrMsg) then
      Exit;
  end
  else if (N >= 9) and
          (Hdr[0] = Ord('/')) and (Hdr[1] = Ord('*')) and (Hdr[2] = Ord(' ')) and
          (Hdr[3] = Ord('X')) and (Hdr[4] = Ord('P')) and (Hdr[5] = Ord('M')) and
          (Hdr[6] = Ord(' ')) and (Hdr[7] = Ord('*')) and (Hdr[8] = Ord('/')) then
  begin
    if not LazValidateXpmStream(S, 0, FileSize, ErrMsg) then
      Exit;
  end;

  S.Position := 0;
  Result := True;
end;

function laz_image_load_file(ImgObj: TLazHandle; FilePath: PChar): Int32; LAZ_CALL;
var
  Pic: TPicture;
  FS: TFileStream;
  ErrMsg: string;
begin
  LazClearError;
  if (ImgObj = nil) or (FilePath = nil) or not (TObject(ImgObj) is TImage) then
  begin
    LazSetError(LAZ_ERR_INVALID, 'laz_image_load_file: invalid arguments');
    Exit(LAZ_ERR_INVALID);
  end;
  try
    // Single-handle open (matches TPicture.LoadFromFile sharing mode) to avoid TOCTOU.
    FS := TFileStream.Create(string(FilePath), fmOpenRead or fmShareDenyWrite);
    try
      if not LazValidateImageStream(FS, ErrMsg) then
      begin
        LazSetError(LAZ_ERR_INVALID, 'laz_image_load_file: ' + ErrMsg);
        Exit(LAZ_ERR_INVALID);
      end;
      Pic := TImage(ImgObj).Picture;
      Pic.LoadFromStream(FS);
    finally
      FS.Free;
    end;
    // LAB-11: TPicture.LoadFromFile clears Picture.Graphic without raising on 0-byte files.
    if (Pic.Graphic = nil) or (Pic.Width <= 0) or (Pic.Height <= 0) then
    begin
      LazSetError(LAZ_ERR_INVALID, 'laz_image_load_file: empty or invalid image file');
      Exit(LAZ_ERR_INVALID);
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

function laz_dtp_get_unix(DtpObj: TLazHandle): Int64; LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticDtpGetUnix) then
    Result := GLazStaticDtpGetUnix(DtpObj)
  else
    Result := 0;
end;
{$ELSEIF DEFINED(LAZ_FEAT_DATETIME)}
begin
  Result := 0;
  try
    if (DtpObj <> nil) and (TObject(DtpObj) is TDateTimePicker) then
      Result := DateTimeToUnix(TDateTimePicker(DtpObj).DateTime, False);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;
{$ELSE}
begin Result := 0; end;
{$ENDIF}

procedure laz_dtp_set_unix(DtpObj: TLazHandle; UnixTime: Int64); LAZ_CALL;
{$IF DEFINED(LAZ_STATIC_LIB)}
begin
  if Assigned(GLazStaticDtpSetUnix) then
    GLazStaticDtpSetUnix(DtpObj, UnixTime);
end;
{$ELSEIF DEFINED(LAZ_FEAT_DATETIME)}
begin
  try
    if (DtpObj <> nil) and (TObject(DtpObj) is TDateTimePicker) then
      TDateTimePicker(DtpObj).DateTime := UnixToDateTime(UnixTime, False);
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;
{$ELSE}
begin end;
{$ENDIF}

procedure laz_tray_show_balloon(TrayObj: TLazHandle); LAZ_CALL;
{$IFDEF LCLCocoa}
var
  Bun: NSBundle;
{$ENDIF}
begin
  try
    if (TrayObj <> nil) and (TObject(TrayObj) is TCustomTrayIcon) then
    begin
      {$IFDEF LCLCocoa}
      // LAB-16: On macOS 11+, UNUserNotificationCenter.currentNotificationCenter throws an
      // uncaught NSInternalInconsistencyException (SIGABRT) when launched outside a .app bundle.
      Bun := NSBundle.mainBundle;
      if (Bun = nil) or (Bun.bundleIdentifier = nil) or (Bun.bundleIdentifier.length = 0) then
        Exit;
      {$ENDIF}
      {$IFDEF LCLGTK3}
      if gdk_display_get_default() = nil then
        Exit;
      {$ENDIF}
      TCustomTrayIcon(TrayObj).ShowBalloonHint;
    end;
  except
    on E: Exception do
      LazSetError(LAZ_ERR_EXCEPTION, E.Message);
  end;
end;

procedure LazCancelPendingSyncTasks(CloseDispatcher: Boolean);
var
  I: Integer;
  SyncNode: PLazSyncTask;
begin
  if GAsyncLock = nil then Exit;
  GAsyncLock.Acquire;
  try
    if CloseDispatcher then
      GAsyncClosed := True;
    if GSyncPending <> nil then
    begin
      for I := GSyncPending.Count - 1 downto 0 do
      begin
        SyncNode := PLazSyncTask(GSyncPending[I]);
        GSyncPending.Delete(I);
        if SyncNode <> nil then
        begin
          SyncNode^.ErrCode := LAZ_ERR_INVALID;
          SyncNode^.ErrMsg := 'laz_run_on_ui cancelled during runtime shutdown';
          if SyncNode^.DoneEvt <> nil then
            SyncNode^.DoneEvt.SetEvent;
        end;
      end;
    end;
  finally
    GAsyncLock.Release;
  end;
end;

procedure CleanupPendingAsyncTasks;
var
  I: Integer;
  Node: PLazAsyncTask;
begin
  LazCancelPendingSyncTasks(True);
  if (Application <> nil) and (GAsyncDispatcher <> nil) then
  begin
    try
      if (TMethod(Application.OnException).Data = Pointer(GAsyncDispatcher)) and
         (TMethod(Application.OnException).Code = Pointer(@TAsyncDispatcher.HandleAppException)) then
        Application.OnException := nil;
      Application.RemoveAsyncCalls(GAsyncDispatcher);
    except
    end;
  end;
  if GAsyncLock <> nil then
  begin
    GAsyncLock.Acquire;
    try
      if GAsyncPending <> nil then
      begin
        for I := GAsyncPending.Count - 1 downto 0 do
        begin
          Node := PLazAsyncTask(GAsyncPending[I]);
          GAsyncPending.Delete(I);
          if Node <> nil then
          begin
            if Assigned(Node^.Dtor) then
            begin
              try Node^.Dtor(Node^.UserData); except end;
            end;
            Dispose(Node);
          end;
        end;
      end;
      FreeAndNil(GAsyncPending);
      FreeAndNil(GSyncPending);
      FreeAndNil(GAsyncDispatcher);
    finally
      GAsyncLock.Release;
    end;
    FreeAndNil(GAsyncLock);
  end;
end;

initialization
  {$IFDEF UNIX}
  LazRestoreNumericLocale;
  {$ENDIF}
  GAsyncLock := SyncObjs.TCriticalSection.Create;
  GAsyncPending := TFPList.Create;
  GSyncPending := TFPList.Create;
  GAsyncDispatcher := TAsyncDispatcher.Create;

finalization
  CleanupPendingAsyncTasks;
{$IFDEF MSWINDOWS}
  {$PUSH}{$WARN 5044 OFF}
  if GAppOwnerHwnd <> 0 then
  begin
    if (WidgetSet <> nil) and (WidgetSet.AppHandle = GAppOwnerHwnd) then
      WidgetSet.AppHandle := 0;
    if Windows.IsWindow(GAppOwnerHwnd) then
      Windows.DestroyWindow(GAppOwnerHwnd);
    GAppOwnerHwnd := 0;
  end;
  {$POP}
{$ENDIF}

end.
