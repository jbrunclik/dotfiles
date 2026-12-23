# JankyBorders, patched so the border windows stay out of screen-share
# pickers. Each border is a separate window owned by `borders`, so Zoom's
# "Windows" list showed a blank "borders" tile for every open window
# (upstream: FelixKratz/JankyBorders#31, #166, closed as Zoom's to fix).
#
# The patch below:
# - lifts the border windows from layer 0 to 1. Zoom lists only layer-0
#   windows, and ignores sharing state. The catch: a border now draws over
#   any normal window covering its target, not under it.
# - turns off sharing for them, which keeps the border out of screenshots,
#   recordings and full-screen shares too.
# - gives each bottom corner its own radius. macOS 27 rounds a window's corner
#   more when it is close to the built-in display's own corner (35 pt minus the
#   distance; 16 pt elsewhere), and reports a radius of 0 for such windows.
#   Upstream then drew 9 pt all round and the desktop showed through the gap.
#
# Otherwise this is the upstream formula (felixkratz/formulae). To update,
# bump url and sha256 to the new tag; if the patch no longer applies,
# regenerate it against that tag.
class Borders < Formula
  desc "Window border system for macOS"
  homepage "https://github.com/FelixKratz/JankyBorders"
  url "https://github.com/FelixKratz/JankyBorders/archive/refs/tags/v1.9.0.tar.gz"
  sha256 "70b5bff531b67a082cc0108d88a8355ba5e7c8326285533143c185efdf21769f"
  license "GPL-3.0-only"
  revision 1

  env :std

  patch :DATA

  def install
    # The makefile sets its own flags
    ENV.delete("CFLAGS")
    ENV.delete("LDFLAGS")
    ENV.delete("CXXFLAGS")
    system "make"
    system "codesign", "--force", "-s", "-", "bin/borders"
    bin.install "bin/borders"
    man1.install "docs/borders.1"
  end

  service do
    run opt_bin/"borders"
    environment_variables PATH: std_service_path_env, LANG: "en_US.UTF-8"
    keep_alive true
    process_type :interactive
    log_path var/"log/borders/borders.out.log"
    error_log_path var/"log/borders/borders.err.log"
  end

  test do
    assert_path_exists bin/"borders"
  end
end

__END__
diff --git i/src/border.c w/src/border.c
index 0c0a28e..add75ee 100644
--- i/src/border.c
+++ w/src/border.c
@@ -55,9 +55,39 @@ static bool border_calculate_bounds(struct border* border, CGRect* frame, struct
   return true;
 }
 
+// macOS 27 rounds a window's corner to match the built-in display's own corner
+// when it is close to it, and then reports no radius at all, as the four differ
+#define DISPLAY_RADIUS 35.f
+
+static float border_corner_radius(struct border* border, float dx, float dy) {
+  if (dx < 0 || dy < 0) return border->radius;
+  return fmaxf(border->radius, DISPLAY_RADIUS - (dx + dy) / 2.f);
+}
+
+static struct corners border_corners(struct border* border, CGRect window) {
+  struct corners corners = { border->radius, border->radius };
+  CGPoint center = { CGRectGetMidX(window), CGRectGetMidY(window) };
+  CGDirectDisplayID display;
+  uint32_t count = 0;
+  if (CGGetDisplaysWithPoint(center, 1, &display, &count) != kCGErrorSuccess
+      || count == 0 || !CGDisplayIsBuiltin(display)) {
+    return corners;
+  }
+  CGRect screen = CGDisplayBounds(display);
+  float bottom = CGRectGetMaxY(screen) - CGRectGetMaxY(window);
+  corners.left = border_corner_radius(border,
+                                      CGRectGetMinX(window) - CGRectGetMinX(screen),
+                                      bottom                                        );
+  corners.right = border_corner_radius(border,
+                                       CGRectGetMaxX(screen) - CGRectGetMaxX(window),
+                                       bottom                                        );
+  return corners;
+}
+
 static void border_draw(struct border* border, CGRect frame, struct settings* settings) {
   CGContextSaveGState(border->context);
   border->needs_redraw = false;
+  border->corners = border_corners(border, border->target_bounds);
   struct color_style color_style = border->focused
                                    ? settings->active_window
                                    : settings->inactive_window;
@@ -92,11 +122,11 @@ static void border_draw(struct border* border, CGRect frame, struct settings* se
 
     CGPathAddRect(inner_clip_path, NULL, path_rect);
   } else {
-    CGPathAddRoundedRect(inner_clip_path,
-                         NULL,
-                         CGRectInset(path_rect, 1.0, 1.0),
-                         border->inner_radius,
-                         border->inner_radius             );
+    drawing_add_corners(inner_clip_path,
+                        CGRectInset(path_rect, 1.0, 1.0),
+                        border->inner_radius,
+                        border->corners.left + 1,
+                        border->corners.right + 1        );
   }
   drawing_clip_between_rect_and_path(border->context, frame, inner_clip_path);
 
@@ -124,7 +154,19 @@ static void border_draw(struct border* border, CGRect frame, struct settings* se
                                            true            );
     }
 
-    if (color_style.stype == COLOR_STYLE_SOLID
+    if (settings->border_style != BORDER_STYLE_ROUND_UNIFORM
+        && (color_style.stype == COLOR_STYLE_SOLID
+            || color_style.stype == COLOR_STYLE_GLOW)) {
+      CGMutablePathRef stroke_path = CGPathCreateMutable();
+      drawing_add_corners(stroke_path,
+                          path_rect,
+                          corner_radius,
+                          border->corners.left,
+                          border->corners.right);
+      CGContextAddPath(border->context, stroke_path);
+      CGContextStrokePath(border->context);
+      CFRelease(stroke_path);
+    } else if (color_style.stype == COLOR_STYLE_SOLID
        || color_style.stype == COLOR_STYLE_GLOW) {
       drawing_draw_rounded_rect_with_inset(border->context,
                                            path_rect,
@@ -193,6 +235,7 @@ void border_update_internal(struct border* border, struct settings* settings) {
   } 
 
   int level = window_level(cid, border->target_wid);
+  if (level == 0) level = 1;
   int sub_level = window_sub_level(cid, border->target_wid);
 
   if (!border->wid) {
@@ -331,6 +374,12 @@ void border_move(struct border* border) {
     }
     border->target_bounds = window_frame;
     border->origin = origin;
+    struct corners corners = border_corners(border, window_frame);
+    if (border->wid && (corners.left != border->corners.left
+                        || corners.right != border->corners.right)) {
+      border->needs_redraw = true;
+      border_update_internal(border, settings);
+    }
     pthread_mutex_unlock(&border->mutex);
   });
 }
diff --git i/src/border.h w/src/border.h
index ec357ad..220c2ab 100644
--- i/src/border.h
+++ w/src/border.h
@@ -58,6 +58,9 @@ struct event_buffer {
   int64_t last_coalesce_attempt;
 };
 
+// The radii of the bottom corners; the top ones have border->radius
+struct corners { float left, right; };
+
 struct border {
   pthread_mutex_t mutex;
   int cid;
@@ -73,6 +76,7 @@ struct border {
 
   float radius;
   float inner_radius;
+  struct corners corners;
 
   CGPoint origin;
   CGRect frame;
diff --git i/src/misc/drawing.h w/src/misc/drawing.h
index e98394b..c5ebc5e 100644
--- i/src/misc/drawing.h
+++ w/src/misc/drawing.h
@@ -65,6 +65,22 @@ static inline void drawing_add_rounded_rect(CGContextRef context, CGRect rect, f
   CFRelease(stroke_path);
 }
 
+// A rounded rect with its own radius for each bottom corner (y points up)
+static inline void drawing_add_corners(CGMutablePathRef path, CGRect rect, float top, float left, float right) {
+  float limit = fmin(rect.size.width, rect.size.height) / 2.f;
+  top = fminf(top, limit);
+  left = fminf(left, limit);
+  right = fminf(right, limit);
+  float x0 = CGRectGetMinX(rect), x1 = CGRectGetMaxX(rect);
+  float y0 = CGRectGetMinY(rect), y1 = CGRectGetMaxY(rect);
+  CGPathMoveToPoint(path, NULL, x0 + left, y0);
+  CGPathAddArcToPoint(path, NULL, x1, y0, x1, y1, right);
+  CGPathAddArcToPoint(path, NULL, x1, y1, x0, y1, top);
+  CGPathAddArcToPoint(path, NULL, x0, y1, x0, y0, top);
+  CGPathAddArcToPoint(path, NULL, x0, y0, x1, y0, left);
+  CGPathCloseSubpath(path);
+}
+
 static inline void drawing_draw_square_with_inset(CGContextRef context, CGRect rect, float inset) {
   drawing_add_rect_with_inset(context, rect, inset);
   CGContextFillPath(context);
diff --git i/src/misc/extern.h w/src/misc/extern.h
index b41137b..e9d5671 100644
--- i/src/misc/extern.h
+++ w/src/misc/extern.h
@@ -20,6 +20,7 @@ extern CGError SLSReleaseConnection(int cid);
 extern CGError SLSWindowIsOrderedIn(int cid, uint32_t wid, bool* shown);
 extern CGError SLSGetWindowBounds(int cid, uint32_t wid, CGRect *frame);
 extern CGError CGSNewRegionWithRect(CGRect *rect, CFTypeRef *outRegion);
+extern CGError SLSSetWindowSharingState(int cid, uint32_t wid, int state);
 extern CGError SLSNewWindow(int cid, int type, float x, float y, CFTypeRef region, uint32_t *wid);
 extern CGError SLSNewWindowWithOpaqueShapeAndContext(int cid, int type, CFTypeRef region, CFTypeRef opaque_shape, int options, uint64_t *tags, float x, float y, int tag_size, uint32_t *wid, void *context);
 extern CGError SLSReleaseWindow(int cid, uint32_t wid);
diff --git i/src/misc/window.h w/src/misc/window.h
index 6203f3d..bb2f6db 100644
--- i/src/misc/window.h
+++ w/src/misc/window.h
@@ -266,6 +266,7 @@ static inline uint32_t window_create(int cid, CGRect frame, bool hidpi, bool unm
   SLSSetWindowTags(cid, wid, &set_tags, 64);
   SLSClearWindowTags(cid, wid, &clear_tags, 64);
   SLSSetWindowOpacity(cid, wid, 0);
+  SLSSetWindowSharingState(cid, wid, kCGWindowSharingNone);
 
   CFIndex shadow_density = 0;
   CFNumberRef shadow_density_cf = CFNumberCreate(kCFAllocatorDefault,
diff --git i/src/windows.c w/src/windows.c
index c2eb000..b58507c 100644
--- i/src/windows.c
+++ w/src/windows.c
@@ -72,7 +72,7 @@ bool windows_window_create(struct table* windows, uint32_t wid, uint64_t sid) {
             }
             if (radii_ref) CFRelease(radii_ref);
           }
-          radius = radius > 0 ? radius : 9;
+          radius = radius > 0 ? radius : 16;
 
           border->radius = radius;
           border->inner_radius = radius + 1;
