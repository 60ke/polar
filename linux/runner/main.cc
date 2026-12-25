#include "my_application.h"

// On Plasma with compositor-managed Fcitx, let KWin map the surface-local
// caret to its output. The direct GTK Fcitx module cannot know the global
// Wayland window origin. Keep the user's selection on other configurations.
static void configure_input_method() {
  const gchar* backend = g_getenv("GDK_BACKEND");
  const gchar* module = g_getenv("GTK_IM_MODULE");
  const gchar* desktop = g_getenv("XDG_CURRENT_DESKTOP");
  if (!g_getenv("WAYLAND_DISPLAY") ||
      (backend && !g_str_has_prefix(backend, "wayland")) ||
      g_strcmp0(g_getenv("XDG_SESSION_TYPE"), "wayland") != 0 || !desktop ||
      !g_strrstr(desktop, "KDE") ||
      (g_strcmp0(module, "fcitx") != 0 && g_strcmp0(module, "fcitx5") != 0))
    return;

  g_autofree gchar* path =
      g_build_filename(g_get_user_config_dir(), "kwinrc", nullptr);
  // KConfig has nested groups such as [Tiling][monitor] that GKeyFile
  // rejects. Parse just the Wayland section, independent of other groups.
  g_autofree gchar* contents = nullptr;
  if (!g_file_get_contents(path, &contents, nullptr, nullptr)) return;
  g_auto(GStrv) lines = g_strsplit(contents, "\n", -1);
  g_autoptr(GString) section = g_string_new(nullptr);
  bool in_wayland = false;
  for (gchar** line = lines; *line; ++line) {
    const gchar* value = g_strstrip(*line);
    if (*value == '[') in_wayland = g_str_equal(value, "[Wayland]");
    if (in_wayland) g_string_append_printf(section, "%s\n", value);
  }
  g_autoptr(GKeyFile) config = g_key_file_new();
  if (!g_key_file_load_from_data(config, section->str, section->len,
                                 G_KEY_FILE_NONE, nullptr))
    return;
  g_autofree gchar* input =
      g_key_file_get_string(config, "Wayland", "InputMethod", nullptr);
  if (!input || !g_str_has_suffix(input, "org.fcitx.Fcitx5.desktop")) return;
  if (g_key_file_has_key(config, "Wayland", "VirtualKeyboardEnabled",
                         nullptr) &&
      !g_key_file_get_boolean(config, "Wayland", "VirtualKeyboardEnabled",
                              nullptr))
    return;

  g_autofree gchar* preferred = g_strconcat("wayland:", module, nullptr);
  g_setenv("GTK_IM_MODULE", preferred, TRUE);
}

int main(int argc, char** argv) {
  configure_input_method();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
