/*
 * test-inert-plugin - a GTK3 "plugin" for test-inert-loader. It calls the
 * functions GTK-NoCSD hooks and checks whether the library acted:
 *
 *   loaded as "compiz" (inert): no crash handler for SIGSEGV, the titlebar
 *   left as set, and g_module_symbol hands out GTK's own gtk_window_present;
 *   under another name (control): the library is active, GTK_CSD=0 and
 *   g_module_symbol hands out the library's gtk_window_present.
 *
 * It also prints GTK_CSD and LD_PRELOAD as the preloaded constructors left
 * them ("ENV" lines) and again after the GTK calls ("ENV-END" lines);
 * run-inert.sh compares them with what it exported.
 *
 * Returns 0 when the expectation for the name holds.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <gmodule.h>
#include <gtk/gtk.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int failures;

static void check(int ok, const char *what)
{
	printf("  %s: %s\n", ok ? "ok" : "FAIL", what);
	if (!ok)
		failures++;
}

static int is_compiz(void)
{
	char path[4096];
	ssize_t length = readlink("/proc/self/exe", path, sizeof(path) - 1);
	if (length <= 0)
		return 0;
	path[length] = '\0';
	const char *base = strrchr(path, '/');
	return strcmp(base != NULL ? base + 1 : path, "compiz") == 0;
}

static void spin(int ms)
{
	gint64 end = g_get_monotonic_time() + ms * 1000;
	while (g_get_monotonic_time() < end) {
		while (gtk_events_pending())
			gtk_main_iteration_do(FALSE);
		g_usleep(10000);
	}
}

static void print_environment(const char *tag)
{
	const char *names[] = { "GTK_CSD", "LD_PRELOAD" };

	for (size_t i = 0; i < G_N_ELEMENTS(names); i++) {
		const char *value = getenv(names[i]);
		if (value != NULL)
			printf("%s %s=%s\n", tag, names[i], value);
		else
			printf("%s %s unset\n", tag, names[i]);
	}
	fflush(stdout);
}

static int from_nocsd(gpointer address)
{
	Dl_info info;
	return address != NULL && dladdr(address, &info) != 0 &&
	       info.dli_fname != NULL && strstr(info.dli_fname, "gtk-nocsd") != NULL;
}

int test_inert_run(void)
{
	int inert = is_compiz();

	printf("== %s run\n", inert ? "inert (compiz)" : "control");
	print_environment("ENV");

	gtk_init(NULL, NULL);
	GtkWidget *window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
	GtkWidget *header = gtk_header_bar_new();
	gtk_window_set_titlebar(GTK_WINDOW(window), header);
	gtk_widget_show_all(window);
	gtk_window_present(GTK_WINDOW(window));
	spin(500);

	GtkBuilder *builder = gtk_builder_new_from_string("<interface/>", -1);
	GtkWidget *about = gtk_about_dialog_new();
	GdkRectangle extents;
	gdk_window_get_frame_extents(gtk_widget_get_window(window), &extents);
	GObject *label = g_object_new(GTK_TYPE_LABEL, NULL);

	gpointer present = NULL;
	GModule *gtk = g_module_open("libgtk-3.so.0", G_MODULE_BIND_LAZY);
	if (gtk != NULL)
		g_module_symbol(gtk, "gtk_window_present", &present);

	struct sigaction segv;
	sigaction(SIGSEGV, NULL, &segv);
	const char *csd_after = getenv("GTK_CSD");

	check(builder != NULL && about != NULL && label != NULL,
	      "the hooked functions returned their objects");
	check(present != NULL, "g_module_symbol found gtk_window_present");

	if (inert) {
		check(segv.sa_handler == SIG_DFL, "no SIGSEGV handler installed");
		check(gtk_window_get_titlebar(GTK_WINDOW(window)) == header,
		      "the titlebar is left as set");
		check(!from_nocsd(present),
		      "g_module_symbol gave GTK's own gtk_window_present");
	} else {
		check(g_strcmp0(csd_after, "0") == 0, "GTK_CSD=0 set by the library");
		check(from_nocsd(present),
		      "g_module_symbol gave the library's gtk_window_present");
	}

	print_environment("ENV-END");

	gtk_widget_destroy(about);
	gtk_widget_destroy(window);
	g_object_unref(builder);
	g_object_ref_sink(label);
	g_object_unref(label);

	printf("== %s\n", failures == 0 ? "PASS" : "FAIL");
	return failures == 0 ? 0 : 1;
}
