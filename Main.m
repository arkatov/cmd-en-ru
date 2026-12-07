#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <IOKit/hidsystem/IOLLEvent.h>
#include <assert.h>

static int candidate = -1;
static CFMachPortRef tap;
static NSMenuItem *status;

static int commandTap(CGEventType type, int key, CGEventFlags flags) {
    if (type != kCGEventFlagsChanged) {
        candidate = -1;
        return -1;
    }
    CGEventFlags side;
    if (key == kVK_Command) side = NX_DEVICELCMDKEYMASK;
    else if (key == kVK_RightCommand) side = NX_DEVICERCMDKEYMASK;
    else {
        candidate = -1;
        return -1;
    }

    int previous = candidate;
    candidate = -1;
    CGEventFlags modifiers = kCGEventFlagMaskShift | kCGEventFlagMaskControl |
        kCGEventFlagMaskAlternate | kCGEventFlagMaskSecondaryFn;
    if (flags & side) {
        CGEventFlags otherSide = NX_DEVICELCMDKEYMASK | NX_DEVICERCMDKEYMASK;
        if (!(flags & (modifiers | (otherSide ^ side)))) candidate = key;
    } else if (previous == key && !(flags & (modifiers | kCGEventFlagMaskCommand))) {
        return key;
    }
    return -1;
}

static BOOL hasLanguage(TISInputSourceRef source, NSString *language) {
    NSArray<NSString *> *languages = (__bridge NSArray *)TISGetInputSourceProperty(
        source, kTISPropertyInputSourceLanguages);
    for (NSString *code in languages) {
        NSString *base = [[code componentsSeparatedByCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@"-_"]] firstObject];
        if ([base isEqualToString:language]) return YES;
    }
    return NO;
}

static void selectLanguage(NSString *language) {
    TISInputSourceRef current = TISCopyCurrentKeyboardInputSource();
    BOOL alreadySelected = current && hasLanguage(current, language);
    if (current) CFRelease(current);
    if (alreadySelected) {
        status.title = @"Переключение включено";
        return;
    }

    NSDictionary *filter = @{
        (__bridge NSString *)kTISPropertyInputSourceCategory: (__bridge NSString *)kTISCategoryKeyboardInputSource,
        (__bridge NSString *)kTISPropertyInputSourceIsSelectCapable: @YES
    };
    NSArray *sources = CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)filter, false));
    for (id item in sources) {
        TISInputSourceRef source = (__bridge TISInputSourceRef)item;
        if (hasLanguage(source, language) && TISSelectInputSource(source) == noErr) {
            status.title = @"Переключение включено";
            return;
        }
    }
    status.title = [NSString stringWithFormat:@"Добавьте %@ в источники ввода", language.uppercaseString];
}

static CGEventRef observe(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        candidate = -1;
        CGEventTapEnable(tap, true);
        return event;
    }
    int key = type == kCGEventFlagsChanged ? (int)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode) : -1;
    int tapped = commandTap(type, key, CGEventGetFlags(event));
    if (tapped >= 0) selectLanguage(tapped == kVK_Command ? @"en" : @"ru");
    return event;
}

static void startMonitoring(void) {
    if (tap || !CGPreflightListenEventAccess()) return;
    CGEventMask events = CGEventMaskBit(kCGEventFlagsChanged) | CGEventMaskBit(kCGEventKeyDown)
        | CGEventMaskBit(kCGEventLeftMouseDown) | CGEventMaskBit(kCGEventRightMouseDown)
        | CGEventMaskBit(kCGEventOtherMouseDown) | CGEventMaskBit(kCGEventScrollWheel);
    tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionListenOnly, events, observe, NULL);
    if (!tap) return;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    status.title = @"Переключение включено";
}

@interface AppMenu : NSObject <NSMenuDelegate>
- (void)permissions:(id)sender;
@end

@implementation AppMenu
- (void)menuWillOpen:(NSMenu *)menu {
    startMonitoring();
}
- (void)permissions:(id)sender {
    CGRequestListenEventAccess();
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}
@end

static void checkCommandTaps(void) {
    CGEventFlags left = kCGEventFlagMaskCommand | NX_DEVICELCMDKEYMASK;
    CGEventFlags right = kCGEventFlagMaskCommand | NX_DEVICERCMDKEYMASK;
    assert(commandTap(kCGEventFlagsChanged, kVK_Command, left) == -1);
    assert(commandTap(kCGEventFlagsChanged, kVK_Command, 0) == kVK_Command);
    assert(commandTap(kCGEventFlagsChanged, kVK_RightCommand, right) == -1);
    assert(commandTap(kCGEventFlagsChanged, kVK_RightCommand, 0) == kVK_RightCommand);
    commandTap(kCGEventFlagsChanged, kVK_Command, left);
    commandTap(kCGEventKeyDown, kVK_ANSI_C, left);
    assert(commandTap(kCGEventFlagsChanged, kVK_Command, 0) == -1);
    commandTap(kCGEventFlagsChanged, kVK_Command, left);
    commandTap(kCGEventFlagsChanged, kVK_RightCommand, left | right);
    assert(commandTap(kCGEventFlagsChanged, kVK_Command, right) == -1);
    assert(commandTap(kCGEventFlagsChanged, kVK_RightCommand, 0) == -1);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc == 2 && strcmp(argv[1], "--self-test") == 0) {
            checkCommandTaps();
            return 0;
        }
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) AppMenu *menuDelegate = [AppMenu new];
        NSMenu *menu = [NSMenu new];
        menu.delegate = menuDelegate;
        status = [menu addItemWithTitle:@"Требуется мониторинг ввода" action:nil keyEquivalent:@""];
        [menu addItemWithTitle:@"Левый ⌘ → EN   Правый ⌘ → RU" action:nil keyEquivalent:@""];
        [menu addItem:[NSMenuItem separatorItem]];
        NSMenuItem *permissions = [menu addItemWithTitle:@"Открыть настройки мониторинга ввода"
            action:@selector(permissions:) keyEquivalent:@""];
        permissions.target = menuDelegate;
        [menu addItemWithTitle:@"Выйти" action:@selector(terminate:) keyEquivalent:@"q"].target = app;

        __attribute__((objc_precise_lifetime)) NSStatusItem *item = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
        NSString *iconPath = [[NSBundle mainBundle] pathForResource:@"MenuBarIcon" ofType:@"png"];
        NSImage *icon = iconPath ? [[NSImage alloc] initWithContentsOfFile:iconPath] : nil;
        if (icon) {
            icon.size = NSMakeSize(13, 13);
            icon.template = YES;
            item.button.image = icon;
        } else {
            item.button.title = @"⌘ EN/RU";
        }
        item.button.accessibilityLabel = @"CMD En-Ru Light";
        item.menu = menu;
        startMonitoring();
        if (!tap) CGRequestListenEventAccess();
        [app run];
    }
    return 0;
}
