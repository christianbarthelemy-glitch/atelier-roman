#include "my_application.h"

#include <cstdio>

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Taille de la fenêtre retenue d'une ouverture à l'autre, dans ~/.config/graphiarium/fenetre :
// « largeur hauteur agrandie » (taille hors agrandissement, en pixels logiques).
static gint largeur_fenetre = 1280;
static gint hauteur_fenetre = 820;

static gchar* fichier_fenetre() {
  return g_build_filename(g_get_user_config_dir(), "graphiarium", "fenetre", nullptr);
}

static void lire_taille_fenetre(gboolean* agrandie) {
  g_autofree gchar* chemin = fichier_fenetre();
  g_autofree gchar* contenu = nullptr;
  *agrandie = FALSE;
  if (!g_file_get_contents(chemin, &contenu, nullptr, nullptr)) return;
  gint l = 0, h = 0, m = 0;
  if (sscanf(contenu, "%d %d %d", &l, &h, &m) >= 2 && l >= 400 && h >= 300 && l <= 10000 && h <= 10000) {
    largeur_fenetre = l;
    hauteur_fenetre = h;
    *agrandie = m != 0;
  }
}

static gboolean configure_cb(GtkWidget* widget, GdkEvent* event, gpointer data) {
  GtkWindow* window = GTK_WINDOW(widget);
  if (!gtk_window_is_maximized(window)) {
    gtk_window_get_size(window, &largeur_fenetre, &hauteur_fenetre);
  }
  return FALSE;
}

static gboolean delete_cb(GtkWidget* widget, GdkEvent* event, gpointer data) {
  g_autofree gchar* chemin = fichier_fenetre();
  g_autofree gchar* dossier = g_path_get_dirname(chemin);
  g_mkdir_with_parents(dossier, 0700);
  g_autofree gchar* contenu = g_strdup_printf("%d %d %d\n", largeur_fenetre, hauteur_fenetre,
                                              gtk_window_is_maximized(GTK_WINDOW(widget)) ? 1 : 0);
  g_file_set_contents(chemin, contenu, -1, nullptr);
  return FALSE;  // la fermeture continue (Graphiarium peut encore demander d'enregistrer)
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gboolean agrandie = FALSE;
  lire_taille_fenetre(&agrandie);
  gtk_window_set_default_size(window, largeur_fenetre, hauteur_fenetre);
  if (agrandie) gtk_window_maximize(window);
  g_signal_connect(window, "configure-event", G_CALLBACK(configure_cb), nullptr);
  g_signal_connect(window, "delete-event", G_CALLBACK(delete_cb), nullptr);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "Graphiarium");

  // Icône de la fenêtre : assets/icone.png, livrée avec l'application.
  g_autofree gchar* exe = g_file_read_link("/proc/self/exe", nullptr);
  if (exe != nullptr) {
    g_autofree gchar* dossier = g_path_get_dirname(exe);
    g_autofree gchar* icone =
        g_build_filename(dossier, "data", "flutter_assets", "assets", "icone.png", nullptr);
    gtk_window_set_icon_from_file(window, icone, nullptr);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
