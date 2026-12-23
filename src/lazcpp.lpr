library lazcpp;

{$mode objfpc}{$H+}
{$IFDEF MSWINDOWS}{$R *.res}{$ENDIF}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Interfaces,
  Classes,
  SysUtils,
  Forms,
  laz_types,
  laz_rtti,
  laz_events,
  laz_lfm,
  laz_methods_gen,
  laz_ops{$IFDEF LAZ_STATIC_LIB},
  laz_static_hooks,
  laz_static_rt,
  laz_static_exports{$ENDIF};

{$IFNDEF LAZ_STATIC_LIB}
exports
  // ABI & Error
  laz_abi_version,
  laz_get_abi_info,
  laz_last_error_code,
  laz_last_error_message,
  laz_clear_error,

  // Lifecycle & Native LFM/TPF0 & RTTI Reflection
  laz_create,
  laz_create_control,
  laz_free,
  laz_load_lfm_file,
  laz_load_lfm_memory,
  laz_export_rtti_json,

  // Universal RTTI Property Engine & Declarative Method Dispatch
  laz_prop_exists,
  laz_prop_get_int,
  laz_prop_set_int,
  laz_prop_get_float,
  laz_prop_set_float,
  laz_prop_get_str,
  laz_prop_set_str,
  laz_prop_get_obj,
  laz_prop_set_obj,
  laz_call_method,

  // Typed Leak-Free Events
  laz_on_notify,
  laz_on_close,
  laz_on_close_query,
  laz_on_key,
  laz_on_mouse,
  laz_on_mouse_wheel,
  laz_on_select_cell,
  laz_on_draw_cell,
  laz_on_tree_change,
  laz_on_list_select,
  laz_on_list_data,
  laz_on_drop_files,
  laz_watch_destroy,

  // Application & UI Thread Dispatch
  laz_app_init,
  laz_app_run,
  laz_app_terminate,
  laz_app_process_messages,
  laz_app_set_title,
  laz_app_get_title,
  laz_app_create_form,
  laz_app_main_form,
  laz_is_ui_thread,
  laz_run_on_ui,
  laz_post_to_ui,

  // Dialogs & Clipboard
  laz_show_message,
  laz_message_dlg,
  laz_dialog_execute,
  laz_clipboard_get_text,
  laz_clipboard_set_text,

  // Object / Component / Control / WinControl / Form
  laz_class_name,
  laz_inherits_from,
  laz_find_component,
  laz_component_count,
  laz_component_at,
  laz_set_parent,
  laz_get_parent,
  laz_set_bounds,
  laz_get_bounds,
  laz_get_client_size,
  laz_set_client_size,
  laz_get_hwnd,
  laz_show,
  laz_hide,
  laz_focus,
  laz_focused,
  laz_invalidate,
  laz_repaint,
  laz_bring_to_front,
  laz_send_to_back,
  laz_control_count,
  laz_control_at,
  laz_form_show_modal,
  laz_form_close,
  laz_button_click,

  // TStrings
  laz_strings_count,
  laz_strings_get,
  laz_strings_set,
  laz_strings_add,
  laz_strings_insert,
  laz_strings_delete,
  laz_strings_clear,
  laz_strings_index_of,
  laz_strings_get_text,
  laz_strings_set_text,

  // StringGrid & ValueListEditor
  laz_grid_get_cell,
  laz_grid_set_cell,
  laz_grid_set_col_width,
  laz_grid_set_row_height,
  laz_grid_clear,
  laz_vle_set_value,
  laz_vle_get_value,

  // TreeView
  laz_tree_add_root,
  laz_tree_add_child,
  laz_tree_node_get_text,
  laz_tree_node_set_text,
  laz_tree_node_expand,
  laz_tree_node_collapse,
  laz_tree_node_delete,
  laz_tree_count,
  laz_tree_clear,
  laz_tree_selected,
  laz_tree_set_selected,
  laz_tree_full_expand,
  laz_tree_full_collapse,

  // ListView
  laz_lv_add_column,
  laz_lv_add_item,
  laz_lv_item_get_caption,
  laz_lv_item_set_caption,
  laz_lv_item_add_sub,
  laz_lv_item_get_sub,
  laz_lv_item_get_checked,
  laz_lv_item_set_checked,
  laz_lv_count,
  laz_lv_selected,
  laz_lv_clear,

  // PageControl / Menu / ToolBar / StatusBar
  laz_pc_add_tab,
  laz_pc_page_count,
  laz_pc_get_active_index,
  laz_pc_set_active_index,
  laz_menu_add_item,
  laz_menu_set_shortcut,
  laz_menu_clear,
  laz_menu_popup,
  laz_toolbar_add_button,
  laz_statusbar_add_panel,

  // Canvas / Image / DateTimePicker / TrayIcon
  laz_canvas_move_to,
  laz_canvas_line_to,
  laz_canvas_rectangle,
  laz_canvas_ellipse,
  laz_canvas_text_out,
  laz_canvas_set_pen,
  laz_canvas_set_brush,
  laz_canvas_set_font,
  laz_canvas_polyline,
  laz_canvas_blit_rgba,
  laz_image_load_file,
  laz_dtp_get_unix,
  laz_dtp_set_unix,
  laz_tray_show_balloon;
{$ENDIF}

begin
end.
