// Loaded only into test runs of Godot (see one_copy.sh): the test window never takes the keyboard,
// never comes to the front, and shows no icon in the Dock. Built by one_copy.sh when needed.
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>

static void nothing(id self, SEL cmd, BOOL any) {}
static void nothing0(id self, SEL cmd) {}
static BOOL (*set_policy)(id, SEL, NSInteger);
// Godot also turns itself into a normal app with this older call
static OSStatus transform(const ProcessSerialNumber *who, ProcessApplicationTransformState state) {
	return TransformProcessType(who, kProcessTransformToBackgroundApplication);
}
__attribute__((used, section("__DATA,__interpose"))) static struct { const void *mine, *theirs; } swap[] = {{(const void *)transform, (const void *)TransformProcessType}};
static BOOL policy(id self, SEL cmd, NSInteger wanted) { return set_policy(self, cmd, NSApplicationActivationPolicyProhibited); }
static void to_back(id self, SEL cmd, id sender) { [(NSWindow *)self orderBack:sender]; }

__attribute__((constructor)) static void quiet(void) {
	Class app = [NSApplication class], win = [NSWindow class];
	method_setImplementation(class_getInstanceMethod(app, @selector(activateIgnoringOtherApps:)), (IMP)nothing);
	Method m = class_getInstanceMethod(app, @selector(activate));
	if (m) method_setImplementation(m, (IMP)nothing0);
	set_policy = (void *)method_setImplementation(class_getInstanceMethod(app, @selector(setActivationPolicy:)), (IMP)policy);
	method_setImplementation(class_getInstanceMethod(win, @selector(makeKeyAndOrderFront:)), (IMP)to_back);
	ProcessSerialNumber me = {0, kCurrentProcess};
	TransformProcessType(&me, kProcessTransformToBackgroundApplication); // before macOS brings a new program to the front
}
