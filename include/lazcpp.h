#ifndef LAZCPP_H
#define LAZCPP_H

#include <stdint.h>
#include <stddef.h>

#if defined(_WIN32)
#  define LAZ_CALL __stdcall
#else
#  define LAZ_CALL
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define LAZ_ABI_VERSION 1u

typedef void *LazHandle;

typedef enum LazErrorCode {
    LAZ_OK            = 0,
    LAZ_ERR_INVALID   = 1,
    LAZ_ERR_NOT_FOUND = 2,
    LAZ_ERR_TYPE      = 3,
    LAZ_ERR_EXCEPTION = 4
} LazErrorCode;

#pragma pack(push, 1)
typedef struct LazAbiInfo {
    uint32_t    struct_size;
    uint32_t    abi_version;
    uint32_t    pointer_size;
    uint32_t    flags;
    const char *version_str;
} LazAbiInfo;
#pragma pack(pop)

/* Common LCL enum values (Windows / Lazarus 4.x) */
typedef enum LazAlign {
    LAZ_AL_NONE = 0, LAZ_AL_TOP = 1, LAZ_AL_BOTTOM = 2,
    LAZ_AL_LEFT = 3, LAZ_AL_RIGHT = 4, LAZ_AL_CLIENT = 5, LAZ_AL_CUSTOM = 6
} LazAlign;

typedef enum LazModalResult {
    LAZ_MR_NONE = 0, LAZ_MR_OK = 1, LAZ_MR_CANCEL = 2, LAZ_MR_ABORT = 3,
    LAZ_MR_RETRY = 4, LAZ_MR_IGNORE = 5, LAZ_MR_YES = 6, LAZ_MR_NO = 7
} LazModalResult;

typedef enum LazCloseAction {
    LAZ_CA_NONE = 0, LAZ_CA_HIDE = 1, LAZ_CA_FREE = 2, LAZ_CA_MINIMIZE = 3
} LazCloseAction;

typedef enum LazMsgDlgType {
    LAZ_MT_WARNING = 0, LAZ_MT_ERROR = 1, LAZ_MT_INFORMATION = 2,
    LAZ_MT_CONFIRMATION = 3, LAZ_MT_CUSTOM = 4
} LazMsgDlgType;

typedef enum LazMsgDlgBtnBit {
    LAZ_MB_YES     = 1u << 0,
    LAZ_MB_NO      = 1u << 1,
    LAZ_MB_OK      = 1u << 2,
    LAZ_MB_CANCEL  = 1u << 3,
    LAZ_MB_ABORT   = 1u << 4,
    LAZ_MB_RETRY   = 1u << 5,
    LAZ_MB_IGNORE  = 1u << 6
} LazMsgDlgBtnBit;

typedef enum LazToolBtnStyle {
    LAZ_TBS_BUTTON = 0, LAZ_TBS_CHECK = 1, LAZ_TBS_DROPDOWN = 2,
    LAZ_TBS_SEPARATOR = 3, LAZ_TBS_DIVIDER = 4
} LazToolBtnStyle;

typedef enum LazShiftMask {
    LAZ_SHIFT_SHIFT  = 1u << 0,
    LAZ_SHIFT_ALT    = 1u << 1,
    LAZ_SHIFT_CTRL   = 1u << 2,
    LAZ_SHIFT_LEFT   = 1u << 3,
    LAZ_SHIFT_RIGHT  = 1u << 4,
    LAZ_SHIFT_MIDDLE = 1u << 5,
    LAZ_SHIFT_DOUBLE = 1u << 6
} LazShiftMask;

typedef enum LazGridDrawStateBit {
    LAZ_GD_SELECTED = 1u << 0,
    LAZ_GD_FOCUSED  = 1u << 1,
    LAZ_GD_FIXED    = 1u << 2,
    LAZ_GD_HOT      = 1u << 3
} LazGridDrawStateBit;

/* Typed callback signatures */
typedef void (LAZ_CALL *LazNotifyCb)(LazHandle sender, void *userdata);
typedef void (LAZ_CALL *LazDtorCb)(void *userdata);
typedef void (LAZ_CALL *LazCloseCb)(LazHandle sender, int32_t *action, void *userdata);
typedef void (LAZ_CALL *LazCloseQueryCb)(LazHandle sender, int32_t *can_close, void *userdata);
typedef void (LAZ_CALL *LazKeyCb)(LazHandle sender, uint16_t *key, uint32_t shift, void *userdata);
/* Mouse callback: button is 0=mbLeft, 1=mbRight, 2=mbMiddle, 3=mbExtra1, 4=mbExtra2 for
 * OnMouseDown/OnMouseUp, and -1 (no trigger button; inspect shift mask) for OnMouseMove. */
typedef void (LAZ_CALL *LazMouseCb)(LazHandle sender, int32_t button, uint32_t shift, int32_t x, int32_t y, void *userdata);
typedef void (LAZ_CALL *LazMouseWheelCb)(LazHandle sender, int32_t wheel_delta, uint32_t shift, int32_t x, int32_t y, int32_t *handled, void *userdata);
typedef void (LAZ_CALL *LazSelectCellCb)(LazHandle sender, int32_t col, int32_t row, int32_t *can_select, void *userdata);
typedef void (LAZ_CALL *LazDrawCellCb)(LazHandle sender, LazHandle canvas, int32_t col, int32_t row,
                                       int32_t left, int32_t top, int32_t right, int32_t bottom,
                                       uint32_t state_mask, void *userdata);
typedef void (LAZ_CALL *LazTreeChangeCb)(LazHandle sender, LazHandle node, void *userdata);
typedef void (LAZ_CALL *LazListSelectCb)(LazHandle sender, LazHandle item, int32_t selected, void *userdata);
typedef void (LAZ_CALL *LazListDataCb)(LazHandle sender, LazHandle item, int32_t index, void *userdata);
typedef void (LAZ_CALL *LazDropFilesCb)(LazHandle sender, const char **files, int32_t count, void *userdata);
typedef void (LAZ_CALL *LazUiTaskCb)(void *userdata);

/* ABI & Error */
uint32_t          LAZ_CALL laz_abi_version(void);
const LazAbiInfo *LAZ_CALL laz_get_abi_info(void);
int32_t           LAZ_CALL laz_last_error_code(void);
const char       *LAZ_CALL laz_last_error_message(void);
void              LAZ_CALL laz_clear_error(void);

/* Lifecycle, Native LFM/TPF0 & RTTI Reflection */
LazHandle   LAZ_CALL laz_create(const char *class_name, LazHandle owner);
LazHandle   LAZ_CALL laz_create_control(const char *class_name, LazHandle owner, LazHandle parent);
void        LAZ_CALL laz_free(LazHandle obj);
int32_t     LAZ_CALL laz_load_lfm_file(LazHandle form_obj, const char *file_path);
int32_t     LAZ_CALL laz_load_lfm_memory(LazHandle form_obj, const void *data, int32_t data_len);
const char *LAZ_CALL laz_export_rtti_json(void);

typedef enum LazArgKind {
    LAZ_ARG_INT   = 0,
    LAZ_ARG_FLOAT = 1,
    LAZ_ARG_STR   = 2,
    LAZ_ARG_OBJ   = 3,
    LAZ_ARG_BOOL  = 4
} LazArgKind;

#pragma pack(push, 8)
typedef struct LazVal {
    int32_t kind;
    int32_t _pad;
    union {
        int64_t     i;
        double      f;
        const char *s;
        LazHandle   obj;
    } v;
} LazVal;
#pragma pack(pop)

/* Universal RTTI Property Engine & Declarative Method Dispatch */
int32_t     LAZ_CALL laz_prop_exists(LazHandle obj, const char *prop_path);
int32_t     LAZ_CALL laz_prop_get_int(LazHandle obj, const char *prop_path, int64_t *out_val);
int32_t     LAZ_CALL laz_prop_set_int(LazHandle obj, const char *prop_path, int64_t value);
int32_t     LAZ_CALL laz_prop_get_float(LazHandle obj, const char *prop_path, double *out_val);
int32_t     LAZ_CALL laz_prop_set_float(LazHandle obj, const char *prop_path, double value);
const char *LAZ_CALL laz_prop_get_str(LazHandle obj, const char *prop_path);
int32_t     LAZ_CALL laz_prop_set_str(LazHandle obj, const char *prop_path, const char *value);
LazHandle   LAZ_CALL laz_prop_get_obj(LazHandle obj, const char *prop_path);
int32_t     LAZ_CALL laz_prop_set_obj(LazHandle obj, const char *prop_path, LazHandle value);
int32_t     LAZ_CALL laz_call_method(LazHandle obj, const char *method_name,
                                     const LazVal *args, int32_t argc, LazVal *out_ret);

/* Typed Leak-Free Events */
int32_t LAZ_CALL laz_on_notify(LazHandle obj, const char *event_name, LazNotifyCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_close(LazHandle form_obj, LazCloseCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_close_query(LazHandle form_obj, LazCloseQueryCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_key(LazHandle ctrl_obj, const char *event_name, LazKeyCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_mouse(LazHandle ctrl_obj, const char *event_name, LazMouseCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_mouse_wheel(LazHandle ctrl_obj, LazMouseWheelCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_select_cell(LazHandle grid_obj, LazSelectCellCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_draw_cell(LazHandle grid_obj, LazDrawCellCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_tree_change(LazHandle tree_obj, LazTreeChangeCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_list_select(LazHandle lv_obj, LazListSelectCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_list_data(LazHandle lv_obj, LazListDataCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_on_drop_files(LazHandle form_obj, LazDropFilesCb cb, void *userdata, LazDtorCb dtor);
int32_t LAZ_CALL laz_watch_destroy(LazHandle comp_obj, LazDtorCb on_destroy, void *userdata);

/* Application & UI Thread Dispatch */
void        LAZ_CALL laz_app_init(void);
void        LAZ_CALL laz_app_run(void);
void        LAZ_CALL laz_app_terminate(void);
void        LAZ_CALL laz_app_process_messages(void);
void        LAZ_CALL laz_app_set_title(const char *title);
const char *LAZ_CALL laz_app_get_title(void);
LazHandle   LAZ_CALL laz_app_create_form(void);
LazHandle   LAZ_CALL laz_app_main_form(void);
int32_t     LAZ_CALL laz_is_ui_thread(void);
int32_t     LAZ_CALL laz_run_on_ui(LazUiTaskCb task_cb, void *userdata);
int32_t     LAZ_CALL laz_post_to_ui(LazUiTaskCb task_cb, void *userdata, LazDtorCb dtor);

/* Dialogs & Clipboard */
void        LAZ_CALL laz_show_message(const char *msg);
int32_t     LAZ_CALL laz_message_dlg(const char *msg, int32_t dlg_type, uint32_t buttons_mask);
int32_t     LAZ_CALL laz_dialog_execute(LazHandle dlg_obj);
const char *LAZ_CALL laz_clipboard_get_text(void);
void        LAZ_CALL laz_clipboard_set_text(const char *text);

/* Object / Component / Control / WinControl / Form */
const char *LAZ_CALL laz_class_name(LazHandle obj);
int32_t     LAZ_CALL laz_inherits_from(LazHandle obj, const char *class_name);
LazHandle   LAZ_CALL laz_find_component(LazHandle root, const char *name);
int32_t     LAZ_CALL laz_component_count(LazHandle root);
LazHandle   LAZ_CALL laz_component_at(LazHandle root, int32_t index);
void        LAZ_CALL laz_set_parent(LazHandle ctrl, LazHandle parent);
LazHandle   LAZ_CALL laz_get_parent(LazHandle ctrl);
void        LAZ_CALL laz_set_bounds(LazHandle ctrl, int32_t left, int32_t top, int32_t width, int32_t height);
void        LAZ_CALL laz_get_bounds(LazHandle ctrl, int32_t *left, int32_t *top, int32_t *width, int32_t *height);
void        LAZ_CALL laz_get_client_size(LazHandle ctrl, int32_t *width, int32_t *height);
void        LAZ_CALL laz_set_client_size(LazHandle ctrl, int32_t width, int32_t height);
uintptr_t   LAZ_CALL laz_get_hwnd(LazHandle win_ctrl);
void        LAZ_CALL laz_show(LazHandle ctrl);
void        LAZ_CALL laz_hide(LazHandle ctrl);
void        LAZ_CALL laz_focus(LazHandle win_ctrl);
int32_t     LAZ_CALL laz_focused(LazHandle win_ctrl);
void        LAZ_CALL laz_invalidate(LazHandle ctrl);
void        LAZ_CALL laz_repaint(LazHandle ctrl);
void        LAZ_CALL laz_bring_to_front(LazHandle ctrl);
void        LAZ_CALL laz_send_to_back(LazHandle ctrl);
int32_t     LAZ_CALL laz_control_count(LazHandle win_ctrl);
LazHandle   LAZ_CALL laz_control_at(LazHandle win_ctrl, int32_t index);
int32_t     LAZ_CALL laz_form_show_modal(LazHandle form_obj);
void        LAZ_CALL laz_form_close(LazHandle form_obj);
void        LAZ_CALL laz_button_click(LazHandle btn_obj);

/* TStrings */
int32_t     LAZ_CALL laz_strings_count(LazHandle strs);
const char *LAZ_CALL laz_strings_get(LazHandle strs, int32_t index);
void        LAZ_CALL laz_strings_set(LazHandle strs, int32_t index, const char *value);
int32_t     LAZ_CALL laz_strings_add(LazHandle strs, const char *value);
void        LAZ_CALL laz_strings_insert(LazHandle strs, int32_t index, const char *value);
void        LAZ_CALL laz_strings_delete(LazHandle strs, int32_t index);
void        LAZ_CALL laz_strings_clear(LazHandle strs);
int32_t     LAZ_CALL laz_strings_index_of(LazHandle strs, const char *value);
const char *LAZ_CALL laz_strings_get_text(LazHandle strs);
void        LAZ_CALL laz_strings_set_text(LazHandle strs, const char *value);

/* StringGrid & ValueListEditor */
const char *LAZ_CALL laz_grid_get_cell(LazHandle grid, int32_t col, int32_t row);
void        LAZ_CALL laz_grid_set_cell(LazHandle grid, int32_t col, int32_t row, const char *value);
void        LAZ_CALL laz_grid_set_col_width(LazHandle grid, int32_t col, int32_t width_px);
void        LAZ_CALL laz_grid_set_row_height(LazHandle grid, int32_t row, int32_t height_px);
void        LAZ_CALL laz_grid_clear(LazHandle grid);
void        LAZ_CALL laz_vle_set_value(LazHandle vle, const char *key, const char *value);
const char *LAZ_CALL laz_vle_get_value(LazHandle vle, const char *key);

/* TreeView */
LazHandle   LAZ_CALL laz_tree_add_root(LazHandle tree, const char *text);
LazHandle   LAZ_CALL laz_tree_add_child(LazHandle tree, LazHandle parent_node, const char *text);
const char *LAZ_CALL laz_tree_node_get_text(LazHandle node);
void        LAZ_CALL laz_tree_node_set_text(LazHandle node, const char *text);
void        LAZ_CALL laz_tree_node_expand(LazHandle node, int32_t recurse);
void        LAZ_CALL laz_tree_node_collapse(LazHandle node, int32_t recurse);
void        LAZ_CALL laz_tree_node_delete(LazHandle node);
int32_t     LAZ_CALL laz_tree_count(LazHandle tree);
void        LAZ_CALL laz_tree_clear(LazHandle tree);
LazHandle   LAZ_CALL laz_tree_selected(LazHandle tree);
void        LAZ_CALL laz_tree_set_selected(LazHandle tree, LazHandle node);
void        LAZ_CALL laz_tree_full_expand(LazHandle tree);
void        LAZ_CALL laz_tree_full_collapse(LazHandle tree);

/* ListView */
LazHandle   LAZ_CALL laz_lv_add_column(LazHandle lv, const char *caption, int32_t width_px);
LazHandle   LAZ_CALL laz_lv_add_item(LazHandle lv, const char *caption);
const char *LAZ_CALL laz_lv_item_get_caption(LazHandle item);
void        LAZ_CALL laz_lv_item_set_caption(LazHandle item, const char *caption);
void        LAZ_CALL laz_lv_item_add_sub(LazHandle item, const char *sub_text);
const char *LAZ_CALL laz_lv_item_get_sub(LazHandle item, int32_t index);
int32_t     LAZ_CALL laz_lv_item_get_checked(LazHandle item);
void        LAZ_CALL laz_lv_item_set_checked(LazHandle item, int32_t checked);
int32_t     LAZ_CALL laz_lv_count(LazHandle lv);
LazHandle   LAZ_CALL laz_lv_selected(LazHandle lv);
void        LAZ_CALL laz_lv_clear(LazHandle lv);

/* PageControl, Menu, ToolBar, StatusBar */
LazHandle LAZ_CALL laz_pc_add_tab(LazHandle pc, const char *caption);
int32_t   LAZ_CALL laz_pc_page_count(LazHandle pc);
int32_t   LAZ_CALL laz_pc_get_active_index(LazHandle pc);
void      LAZ_CALL laz_pc_set_active_index(LazHandle pc, int32_t index);
LazHandle LAZ_CALL laz_menu_add_item(LazHandle menu_or_item, const char *caption);
void      LAZ_CALL laz_menu_set_shortcut(LazHandle item, const char *shortcut_text);
void      LAZ_CALL laz_menu_clear(LazHandle menu_or_item);
void      LAZ_CALL laz_menu_popup(LazHandle popup_menu, int32_t x, int32_t y);
LazHandle LAZ_CALL laz_toolbar_add_button(LazHandle bar, const char *caption, int32_t style);
LazHandle LAZ_CALL laz_statusbar_add_panel(LazHandle bar, const char *text, int32_t width_px);

/* Canvas, Image, DateTimePicker, TrayIcon */
void    LAZ_CALL laz_canvas_move_to(LazHandle canvas_obj, int32_t x, int32_t y);
void    LAZ_CALL laz_canvas_line_to(LazHandle canvas_obj, int32_t x, int32_t y);
void    LAZ_CALL laz_canvas_rectangle(LazHandle canvas_obj, int32_t x1, int32_t y1, int32_t x2, int32_t y2);
void    LAZ_CALL laz_canvas_ellipse(LazHandle canvas_obj, int32_t x1, int32_t y1, int32_t x2, int32_t y2);
void    LAZ_CALL laz_canvas_text_out(LazHandle canvas_obj, int32_t x, int32_t y, const char *text);
void    LAZ_CALL laz_canvas_set_pen(LazHandle canvas_obj, uint32_t color, int32_t width, int32_t style);
void    LAZ_CALL laz_canvas_set_brush(LazHandle canvas_obj, uint32_t color, int32_t style);
void    LAZ_CALL laz_canvas_set_font(LazHandle canvas_obj, const char *name, int32_t size, uint32_t color, int32_t bold);
void    LAZ_CALL laz_canvas_polyline(LazHandle canvas_obj, const int32_t *xy_pairs, int32_t point_count, int32_t closed);
int32_t LAZ_CALL laz_canvas_blit_rgba(LazHandle canvas_obj, int32_t x, int32_t y, int32_t width, int32_t height,
                                      const uint8_t *rgba, int32_t stride_bytes);
int32_t LAZ_CALL laz_image_load_file(LazHandle img_obj, const char *file_path);
int64_t LAZ_CALL laz_dtp_get_unix(LazHandle dtp_obj);
void    LAZ_CALL laz_dtp_set_unix(LazHandle dtp_obj, int64_t unix_time);
void    LAZ_CALL laz_tray_show_balloon(LazHandle tray_obj);

#ifdef __cplusplus
}
#endif

#endif /* LAZCPP_H */
