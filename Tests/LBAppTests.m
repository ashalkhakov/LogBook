// The desktop app's suites (XCTest's, Tests/LBTestCase.h), as ORMKit's
// designer's are: the app's sources compiled into the bundle, its nibs and
// resources the bundle's, run in the test's process. Each test from a
// logbook of its own: a server of its own (Tests/app-check.sh names it,
// LB_SERVER), connected to as the app connects in a run that keeps nothing
// (AppKit/LBRun.h); then what a user does, through the window's controls
// (their identifiers in the XIBs), and what the server has after.
//
//   Tests/app-check.sh build/logbook-server xcrun xctest -XCTest LBLogbookAppTests build/LogbookAppTests.xctest
//
// LBPictureTests (Tests/pictures.sh) and LBTimingTests are run by name.

#import "LBTestCase.h"
#import "LBUnseen.h"
#import "LBRun.h"
#import "LBImport.h"
#import "LBFieldIssues.h"
#import "LBConnectPanel.h"
#import "LBMainWindowController.h"
#import "LBStore.h"
#import "LBLocalStore.h"
#import <ODataKit/ODataTransport.h>
#import "LBConflicts.h"
#import <ODataSync/ODataSyncEngine.h>
#import <ORMRuntime/ORMFlowSession.h>
#import "Vehicle+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "FillUp+CoreDataClass.h"
#import "LBStockProcedures.h"
#import "LBAssets.h"
#import "Asset+CoreDataClass.h"
#import "PlanTask+CoreDataClass.h"
#import "Failure+CoreDataClass.h"
#import "Downtime+CoreDataClass.h"
#import "Labour+CoreDataClass.h"
#import "Move+CoreDataClass.h"
#import "Location+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "PurchaseOrder+CoreDataClass.h"
#import "LBPlaceLists.h"
#import "CrewCoverage+CoreDataClass.h"
#import "Installation+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "LBJobLists.h"
#import "LBJobWindowController.h"
#import "LBTags.h"
#import "LBLabelsView.h"
#import "LBQRCode.h"
#import "StockUnit+CoreDataClass.h"
#ifndef GNUSTEP
#import <CoreImage/CoreImage.h>
#endif
#import "CrewMembership+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "Category+CoreDataClass.h"
#import "Catalog+CoreDataClass.h"
#include <sqlite3.h>
#import "ComponentChange+CoreDataClass.h"
#import "VehicleDriver+CoreDataClass.h"
#import "LBDisplay.h"
#import "Answer+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "MeterReading+CoreDataClass.h"
#import "Document+CoreDataClass.h"
#import "TyreChange+CoreDataClass.h"
#import "TyreSet+CoreDataClass.h"
#import "Income+CoreDataClass.h"
#import "Trip+CoreDataClass.h"
#import "Expense+CoreDataClass.h"
#import "LBAppController.h"
#import "LBAlerts.h"
#import "LBReportData.h"
#import "LBNewAssetSheet.h"
#import "LBReviewController.h"
#import "EquipmentClass+CoreDataClass.h"
#import "LBReportsController.h"
#import "LBRemindersController.h"
#import "LBListsController.h"
#import "LBWorkspace.h"
#import "LBMaintenance.h"
#import "LBMaintenanceController.h"
#import "LBPicker.h"
#import "UDPaneSplitController.h"
#import "LBScreen.h"
#import "LBAnswersController.h"
#import "LBCalendarController.h"
#import "UDCalendarView.h"
#import "UDQuantityField.h"
#import "LBCalendar.h"
#import "LBProcedures.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "CostKind+CoreDataClass.h"
#import "Attachment+CoreDataClass.h"
#import "ExpenseKind+CoreDataClass.h"
#import "Option+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import "WorkRequest+CoreDataClass.h"
#import "ExchangeRate+CoreDataClass.h"
#import "LBStockWindowController.h"
#import "LBStockItemWindowController.h"
#import "LBStockOrderWindowController.h"
#import "LBTasksWindowController.h"
#import "LBWorkOrderWindowController.h"
#import "StockTransfer+CoreDataClass.h"
#import "LBTasks.h"
#import "LBStockCountWindowController.h"
#import "LBCatalogSettingsWindowController.h"
#import "LBShelves.h"
#import "LBLabelSettingsController.h"
#import "Reminder+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"
#import "LBAssetDetails.h"
#import "LBOrdersChange.h"
#import "LBWorkRequests.h"
#import "LBTiming.h"
#import "LBPartsPanelController.h"
#import "LBStockDisplay.h"
#import "LBFormValues.h"
#import "LBSelectors.h"
#import <ORMRuntime/ORMFormSession.h>
#import <ORMRuntime/ORMForm.h>

/* The control of the identifier, in the view or under it. */
static void LBSnapshot(NSWindow *window, NSString *name);
static void LBSpin(void);
/* What is said in red under the field (LBFieldIssues), and its hint (its
   tip); "" for none. */
static NSString *LBSaidAt(LBFieldIssues *issues, NSView *field) {
    LBSpin();
    return field ? [issues problemOf:field].stringValue ?: @"" : @"";
}
static NSString *LBHintAt(LBFieldIssues *issues, NSView *field) {
    LBSpin();
    return field.toolTip ?: @"";
}
/* The line under the field: below it, inside its row's view, tall enough
   for its text, over no other control. */
static BOOL LBProblemReadable(LBFieldIssues *issues, NSView *field) {
    NSTextField *line = [issues problemOf:field];
    if (!line || !line.stringValue.length) return NO;
    NSRect at = line.frame;
    NSSize needed = [line.cell cellSizeForBounds:NSMakeRect(0, 0, NSWidth(at), 10000)];
    BOOL under = field.superview.isFlipped ? NSMinY(at) >= NSMaxY(field.frame) : NSMaxY(at) <= NSMinY(field.frame);
    if (!under || !NSContainsRect(field.superview.bounds, at) || NSHeight(at) < needed.height) return NO;
    for (NSView *each in field.superview.subviews)
        if (each != line && !each.isHidden && [each isKindOfClass:[NSControl class]] && NSIntersectsRect(NSInsetRect(each.frame, 1, 1), at)) return NO;
    return YES;
}
static NSView *LBControl(NSView *view, NSString *identifier) {
    if ([view.identifier isEqualToString:identifier]) return view;
    /* The one window's page not shown (the logbook's, or another
       screen's host): none of it is there for the user. */
    if (view.isHidden && ([view.identifier isEqualToString:@"logbookPage"] || [view.identifier isEqualToString:@"screenHost"])) return nil;
    for (NSView *each in view.subviews) {
        NSView *found = LBControl(each, identifier);
        if (found) return found;
    }
    return nil;
}

/* The run loop let turn, as between a user's events: an array
   controller's add: is done at the next turn. */
static void LBSpin(void) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
}

/* Typed into a field, as a user does: its editor's text, then elsewhere. */
static void LBType(NSWindow *window, NSString *identifier, NSString *text) {
    NSTextField *field = (NSTextField *)LBControl(window.contentView, identifier);
    LBCheck([NSString stringWithFormat:@"a field %@", identifier], field != nil, nil);
    if (!field) return;
    [window makeFirstResponder:field];
    NSTextView *editor = (NSTextView *)[window fieldEditor:NO forObject:field];
    [editor selectAll:nil];
    [editor insertText:text replacementRange:NSMakeRange(NSNotFound, 0)];
    [window makeFirstResponder:nil];
    LBSpin();
}

/* Typed into a field and left there, its editor still open, as a user
   who clicks a button next: what the button does takes what was typed. */
static void LBTypeStaying(NSWindow *window, NSString *identifier, NSString *text) {
    NSTextField *field = (NSTextField *)LBControl(window.contentView, identifier);
    LBCheck([NSString stringWithFormat:@"a field %@", identifier], field != nil, nil);
    if (!field) return;
    [window makeFirstResponder:field];
    NSTextView *editor = (NSTextView *)[window fieldEditor:NO forObject:field];
    [editor selectAll:nil];
    [editor insertText:text replacementRange:NSMakeRange(NSNotFound, 0)];
    LBSpin();
    LBCheck([NSString stringWithFormat:@"%@ still being typed into", identifier], field.currentEditor != nil, window.firstResponder);
}

/* A command of the main menu chosen, as a user does (File > Save, File >
   Revert to Saved): the item found by its action, enabled as the menu
   validates it, sent to the window's responders. */
static void LBMenuCommand(NSWindow *window, SEL action) {
    NSMenuItem *found = nil;
    NSMutableArray<NSMenu *> *menus = [NSMutableArray arrayWithObject:NSApp.mainMenu];
    while (menus.count && !found) {
        NSMenu *menu = menus.firstObject;
        [menus removeObjectAtIndex:0];
        for (NSMenuItem *item in menu.itemArray) {
            if (!found && item.action && LBSameSelector(item.action, action)) found = item;
            if (item.submenu) [menus addObject:item.submenu];
        }
    }
    NSString *name = NSStringFromSelector(action);
    [window makeKeyAndOrderFront:nil];
    LBSpin();
    BOOL enabled = NO;
    id target = nil;
    if (found && NSApp.keyWindow == window) {
        /* The window key: the menu validates the item, and sends it. */
        [found.menu update];
        enabled = found.isEnabled;
        target = [NSApp targetForAction:action to:found.target from:found];
    } else if (found) {
        /* The app not active (another app in front): no window is key,
           so the menu reaches none. The responders AppKit asks for the
           key window asked here: its first responder and those after it,
           the window, its delegate, the app, the app's delegate. */
        for (NSResponder *r = window.firstResponder ?: window; r && !target; r = r.nextResponder) {
            if ([r respondsToSelector:action]) target = r;
        }
        for (id candidate in @[ window, (id)window.delegate ?: [NSNull null], NSApp, (id)NSApp.delegate ?: [NSNull null] ]) {
            if (!target && [candidate respondsToSelector:action]) target = candidate;
        }
        enabled = target && (![target respondsToSelector:@selector(validateMenuItem:)] || [target validateMenuItem:found]);
    }
    LBCheck([NSString stringWithFormat:@"the menu's %@ there and enabled", found.title ?: name], found && enabled,
            [NSString stringWithFormat:@"target %@, key window %@", target, NSApp.keyWindow]);
    if (!found || !enabled) return;
    if (NSApp.keyWindow == window) [found.menu performActionForItemAtIndex:[found.menu indexOfItem:found]];
    else [NSApp sendAction:action to:target from:found];
    LBSpin();
}

static void LBClick(NSWindow *window, NSString *identifier) {
    NSButton *button = (NSButton *)LBControl(window.contentView, identifier);
    LBCheck([NSString stringWithFormat:@"a button %@", identifier], button != nil && button.isEnabled, nil);
    [button performClick:nil];
    LBSpin();
}

/* What the server has: read through a store of its own, kept while its
   objects are looked at. */
static LBStore *LBServerSide;
/* The app's store, offline first: synced before the server is read, so
   that what the server has is what the app saved. */
static LBStore *LBAppStore;

/* That store, opened the first time it is asked for; the app's synced
   first. */
static NSManagedObjectContext *LBServerContext(void) {
    NSError *error = nil;
    if (LBAppStore.local && ![LBAppStore syncAndWait:&error]) NSLog(@"self-test: not synced: %@", error.localizedDescription);
    for (ODataSyncIssue *issue in LBAppStore.local.issues) NSLog(@"self-test: set aside: %@ %@ %ld %@", issue.entityName, issue.key, (long)issue.status, issue.message);
    if (!LBServerSide) {
        /* As the app is signed in, where the server asks for a sign-in. */
        LBServerSide = [[LBStore alloc] initWithServiceRoot:LBRunRoot signIn:LBAppStore.signIn];
        if (![LBServerSide open:NULL]) LBServerSide = nil;
    }
    return LBServerSide.context;
}

/* Saved at the server, as another device would; the app synced after, as
   its timer would. */
static BOOL LBServerSaved(NSError **error) {
    if (![LBServerSide save:error]) return NO;
    NSError *syncError = nil;
    if (LBAppStore.local && ![LBAppStore syncAndWait:&syncError]) NSLog(@"self-test: not synced: %@", syncError.localizedDescription);
    return YES;
}

/* What a cell-based table's column shows in that row, by its value
   binding (arrangedObjects.<key path> of its array controller). */
static NSString *LBColumnText(NSTableView *table, NSString *identifier, NSInteger row) {
    NSTableColumn *column = [table tableColumnWithIdentifier:identifier];
    NSDictionary *bound = [column infoForBinding:NSValueBinding];
    NSArray *values = [bound[NSObservedObjectKey] valueForKeyPath:bound[NSObservedKeyPathKey]];
    if (row < 0 || row >= table.numberOfRows || ![values isKindOfClass:[NSArray class]] || (NSUInteger)row >= values.count) return nil;
    id value = values[(NSUInteger)row];
    return value == [NSNull null] ? nil : [value description];
}

/* What a context has changed, inserted and deleted, said. */
static NSString *LBChangesOf(NSManagedObjectContext *context) {
    NSMutableArray *said = [NSMutableArray array];
    for (NSManagedObject *object in context.insertedObjects) [said addObject:[NSString stringWithFormat:@"+%@ %@", object.entity.name, object.changedValues]];
    for (NSManagedObject *object in context.updatedObjects) [said addObject:[NSString stringWithFormat:@"~%@ %@", object.entity.name, object.changedValues]];
    for (NSManagedObject *object in context.deletedObjects) [said addObject:[NSString stringWithFormat:@"-%@", object.entity.name]];
    return [said componentsJoinedByString:@"; "];
}




static Vehicle *LBVehicleNamed(NSString *name) {
    if (!LBServerContext()) return nil;
    LBServerContext();
    LBStore *other = LBServerSide;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Asset class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(vehicleName)), name];
    return [[other.context executeFetchRequest:fetch error:NULL] firstObject];
}

/* Who the server says drives a vehicle besides its owner. */
static NSArray<NSString *> *LBSharedWith(Vehicle *kept) {
    [LBServerContext() refreshObject:kept mergeChanges:NO];
    NSMutableArray *emails = [NSMutableArray array];
    for (VehicleDriver *sharing in kept.vehicleDrivers) {
        if (sharing.user.email) [emails addObject:sharing.user.email];
    }
    return emails;
}

/* The vehicle shared with Ben, who is not yet in the logbook, and the
   sharing ended: each saved, each on the server. */
static void LBSharingSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    LBType(window, @"shareEmail", @"Ben@Example.org");
    LBClick(window, @"share");
    LBCheck(@"shared, the email as a user of the logbook", [controller.vehicleDrivers.arrangedObjects count] == 1
                && [[controller.drivers valueForKey:NSStringFromSelector(@selector(email))] containsObject:@"ben@example.org"],
            controller.drivers);
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"the sharing saved", !controller.store.context.hasChanges && !controller.lastError,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);
    LBCheck(@"the server has Ben driving it", [LBSharedWith(kept) isEqualToArray:@[ @"ben@example.org" ]], LBSharedWith(kept));
    [controller.vehicleDrivers setSelectionIndex:0];
    LBClick(window, @"unshare");
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"the sharing ended, on the server too", [controller.vehicleDrivers.arrangedObjects count] == 0
                && LBSharedWith(kept).count == 0 && controller.drivers.count == 1, LBSharedWith(kept));
}

/* The pop-up's item of the object titled so, chosen as a user does. */
static void LBChoose(NSWindow *window, NSString *identifier, NSString *title) {
    NSPopUpButton *popUp = (NSPopUpButton *)LBControl(window.contentView, identifier);
    NSInteger index = [popUp indexOfItemWithTitle:title];
    LBCheck([NSString stringWithFormat:@"%@ offers %@", identifier, title], index >= 0, [popUp itemTitles]);
    if (index < 0) return;
    [popUp selectItemAtIndex:index];
    [popUp sendAction:popUp.action to:popUp.target];
    LBSpin();
}

/* A fill-up of the vehicle saved: a record of the Add menu's kind, filled
   in, its form typed into. */
static void LBRecordSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    User *user = controller.store.user;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    /* The inspector: shown, its page as the tab says (no record chosen
       yet: none). */
    NSTabView *pages = controller.inspectorPages;
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBCheck(@"the inspector shown, nothing in it on the Vehicle tab", [controller.workspace.paneSplit isPaneVisible:LBInspectorPane]
                && [pages.selectedTabViewItem.identifier isEqual:@"none"], pages.selectedTabViewItem.identifier);
    [tabs selectTabViewItemWithIdentifier:@"reminders"];
    LBSpin();
    LBCheck(@"Reminders: the inspector has their actions and forms", [pages.selectedTabViewItem.identifier isEqual:@"reminder"]
                && [LBControl(controller.workspace.inspectorPane, @"newReminder") isKindOfClass:[NSButton class]]
                && LBControl(controller.workspace.inspectorPane, @"reminderForms") != nil,
            pages.selectedTabViewItem.identifier);
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    NSPopUpButton *add = (NSPopUpButton *)LBControl(window.contentView, @"addRecord");
    NSArray<NSString *> *kinds = [Record lbKinds];
    LBCheck(@"Add offers each kind of record", add.numberOfItems == (NSInteger)kinds.count + 1, add.itemTitles);
    NSMenuItem *fillUpItem = [add itemAtIndex:(NSInteger)[kinds indexOfObject:NSStringFromClass([FillUp class])] + 1];
    [NSApp sendAction:fillUpItem.action to:fillUpItem.target from:fillUpItem];
    LBSpin();
    FillUp *fillUp = controller.records.selectedObjects.firstObject;
    LBCheck(@"listed once", [controller.records.arrangedObjects count] == 1, controller.records.arrangedObjects);
    LBCheck(@"a new fill-up, chosen, its form shown",
            [fillUp isKindOfClass:[FillUp class]] && [controller.recordForms.selectedTabViewItem.identifier isEqual:@"FillUp"],
            controller.recordForms.selectedTabViewItem.identifier);
    /* Its form in the inspector, not under the list: the list the page's
       height. */
    NSView *timestamp = LBControl(window.contentView, @"FillUpTimestamp");
    BOOL inInspector = [timestamp isDescendantOf:controller.workspace.inspectorPane];
    NSScrollView *list = [controller.records.arrangedObjects count] ? ((NSTableView *)LBControl(window.contentView, @"recordsTable")).enclosingScrollView : nil;
    LBCheck(@"the fill-up's form in the inspector, the records' list down the whole page",
            [pages.selectedTabViewItem.identifier isEqual:@"record"] && inInspector && NSHeight(list.frame) > 400,
            [NSString stringWithFormat:@"page %@, in the inspector %d, the list %.0f high", pages.selectedTabViewItem.identifier, inInspector,
                                       NSHeight(list.frame)]);
    LBCheck(@"filled in: now, here (this Mac's time zone), its driver the user, in the user's units",
            fillUp.timestamp && [fillUp.timeZone isEqualToString:[NSTimeZone localTimeZone].name] && fillUp.driver == user
                && fillUp.mileageDistanceUnit && fillUp.mileageDistanceUnit == user.distanceUnit
                && fillUp.volumeVolumeUnit && fillUp.volumeVolumeUnit == user.volumeUnit && fillUp.vehicle && fillUp.enteredBy == user,
            [NSString stringWithFormat:@"%@ %@ %@ %@", fillUp.timestamp, fillUp.driver.email, fillUp.mileageDistanceUnit.code,
                                       fillUp.volumeVolumeUnit.code]);
    NSPopUpButton *driver = (NSPopUpButton *)LBControl(window.contentView, @"FillUpDriver");
    LBCheck(@"the driver's pop-up shows the user", driver.selectedItem.representedObject == user, driver.titleOfSelectedItem);
    NSDatePicker *date = (NSDatePicker *)LBControl(window.contentView, @"FillUpTimestamp");
    LBCheck(@"its moment shown, in a date and time picker", [date isKindOfClass:[NSDatePicker class]] && date.dateValue
                && (date.datePickerElements & NSHourMinuteDatePickerElementFlag),
            date);
    LBSnapshot(window, @"fill-up-page");
    LBType(window, @"FillUpMileageValue", @"12345");
    LBType(window, @"FillUpVolumeValue", @"40");
    LBType(window, @"FillUpFuel", @"Petrol 95");
    LBType(window, @"FillUpTotalValue", @"60");
    LBType(window, @"FillUpStation", @"Shell");
    LBCheck(@"numbers typed are decimals of the fill-up",
            [fillUp.mileageQuantity isKindOfClass:[NSDecimalNumber class]] && fillUp.mileageQuantity.integerValue == 12345
                && fillUp.volumeQuantity.integerValue == 40 && fillUp.totalAmount.integerValue == 60,
            [NSString stringWithFormat:@"%@ (%@) %@ %@", fillUp.mileageQuantity, [fillUp.mileageQuantity class], fillUp.volumeQuantity,
                                       fillUp.totalAmount]);
    LBType(window, @"FillUpMileageUnit", @"mi");
    LBCheck(@"a unit chosen is the fill-up's", [fillUp.mileageDistanceUnit.code isEqualToString:@"mi"], fillUp.mileageDistanceUnit.code);
    LBType(window, @"FillUpMileageUnit", @"km");
    LBCheck(@"and another", [fillUp.mileageDistanceUnit.code isEqualToString:@"km"], fillUp.mileageDistanceUnit.code);
    LBCheck(@"listed with its cost", [fillUp.lbCost hasPrefix:@"60"], fillUp.lbCost);
    /* LB_SCREENSHOT=file.png: the window as it is now, to look at (macOS). */
    if (getenv("LB_SCREENSHOT")) system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%s'", (long)window.windowNumber, getenv("LB_SCREENSHOT")].UTF8String);
    /* Saved with no driver: the form refuses it, said under the driver's
       pop-up, nothing saved; the driver chosen again, it is gone. */
    LBChoose(window, @"FillUpDriver", @"None");
    LBCheck(@"no driver chosen: none is the fill-up's", fillUp.driver == nil, fillUp.driver.email);
    LBMenuCommand(window, @selector(save:));
    NSView *driverField = LBControl(controller.recordForms, @"FillUpDriver");
    LBCheck(@"saved with no driver: refused by the form, said at the driver, nothing saved",
            LBSaidAt(controller.fieldIssues, driverField).length > 0 && controller.store.context.hasChanges,
            LBSaidAt(controller.fieldIssues, driverField));
    LBCheck(@"each field's hint beside it, from the model: the station's",
            [LBHintAt(controller.fieldIssues, LBControl(controller.recordForms, @"FillUpStation")) isEqualToString:@"Where you filled up."],
            LBHintAt(controller.fieldIssues, LBControl(controller.recordForms, @"FillUpStation")));
    NSTextField *station = (NSTextField *)LBControl(controller.recordForms, @"FillUpStation");
    LBCheck(@"its hint its placeholder too, nothing said under it",
            [[station.cell placeholderString] isEqualToString:@"Where you filled up."] && ![controller.fieldIssues problemOf:station],
            [station.cell placeholderString]);
    LBChoose(window, @"FillUpDriver", user.lbTitle);
    LBCheck(@"the driver chosen again: what was said at it gone",
            fillUp.driver == user && LBSaidAt(controller.fieldIssues, driverField).length == 0,
            LBSaidAt(controller.fieldIssues, driverField));
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"the fill-up saved", !controller.store.context.hasChanges && !controller.lastError,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);
    [LBServerContext() refreshObject:kept mergeChanges:NO];
    FillUp *sent = nil;
    for (Record *record in kept.records) {
        if ([record isKindOfClass:[FillUp class]]) sent = (FillUp *)record;
    }
    LBCheck(@"the server has the fill-up",
            sent && sent.volumeQuantity.integerValue == 40 && [sent.station isEqualToString:@"Shell"] && sent.filledTheTank
                && [sent.driver.email isEqualToString:user.email] && [sent.mileageDistanceUnit.code isEqualToString:@"km"],
            [NSString stringWithFormat:@"%@ %@ %@ %@", sent, sent.volumeQuantity, sent.station, sent.mileageDistanceUnit.code]);
}

/* A receipt attached to the fill-up elsewhere (a phone's photo, synced to
   the server): listed with the record, opened as a file of its name. */
static void LBAttachmentSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    [LBServerContext() refreshObject:kept mergeChanges:NO];
    FillUp *there = nil;
    for (Record *record in kept.records) {
        if ([record isKindOfClass:[FillUp class]]) there = (FillUp *)record;
    }
    Attachment *receipt = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Attachment class])
                                                        inManagedObjectContext:LBServerContext()];
    receipt.id = [NSUUID UUID];
    receipt.fileName = @"receipt-0914.jpg";
    receipt.content = [@"the receipt's photo" dataUsingEncoding:NSUTF8StringEncoding];
    receipt.record = there;
    NSError *error = nil;
    LBCheck(@"a receipt attached to the fill-up elsewhere", there && LBServerSaved(&error), error);
    [controller readAgain];
    LBSpin();
    FillUp *fillUp = nil;
    for (Record *record in controller.records.arrangedObjects) {
        if ([record isKindOfClass:[FillUp class]]) fillUp = (FillUp *)record;
    }
    [controller.records setSelectedObjects:fillUp ? @[ fillUp ] : @[]];
    LBSpin();
    NSArray *names = [controller.attachments.arrangedObjects valueForKey:NSStringFromSelector(@selector(fileName))];
    NSTableView *table = (NSTableView *)LBControl(window.contentView, @"attachmentsTable");
    LBCheck(@"the record's attachment listed beside it", [names isEqualToArray:@[ @"receipt-0914.jpg" ]] && table.numberOfRows == 1, names);
    [controller.attachments setSelectionIndexes:[NSIndexSet indexSet]];
    /* A sync done meanwhile, the record's attachments read again: still
       none chosen. */
    if (LBAppStore.local) [[NSNotificationCenter defaultCenter] postNotificationName:LBLocalStoreDidSyncNotification object:LBAppStore.local];
    LBSpin();
    NSButton *open = (NSButton *)LBControl(window.contentView, @"openAttachment");
    LBCheck(@"nothing to open with no attachment chosen", open && !open.isEnabled,
            [NSString stringWithFormat:@"button %@ enabled %d, chosen %lu of %lu, table's %lu", open, open.isEnabled,
                                       (unsigned long)controller.attachments.selectionIndexes.count,
                                       (unsigned long)[controller.attachments.arrangedObjects count],
                                       (unsigned long)table.selectedRowIndexes.count]);
    [controller.attachments setSelectionIndex:0];
    LBSpin();
    LBClick(window, @"openAttachment");
    Attachment *listed = controller.attachments.selectedObjects.firstObject;
    NSURL *file = listed ? [controller fileOfAttachment:listed error:&error] : nil;
    LBCheck(@"opened as a file of its name, its content", [file.lastPathComponent isEqualToString:@"receipt-0914.jpg"]
                && [[NSData dataWithContentsOfURL:file] isEqualToData:receipt.content] && !controller.lastError,
            error ?: controller.lastError ?: file);
}

static NSArray *LBServerObjects(Class cls, NSPredicate *predicate);
static void LBTypeInCell(NSWindow *window, NSString *table, NSInteger column, NSString *text);
static BOOL LBIs(NSDecimalNumber *number, NSString *value);
static void LBImportSteps(LBMainWindowController *controller);
static void LBBicycleSteps(LBMainWindowController *controller);
static void LBWorkOrderSteps(LBMainWindowController *controller, Vehicle *kept);
static void LBMainTrackSteps(LBMainWindowController *controller);
static void LBInvenTreeSteps(LBMainWindowController *controller);

/* The user's currency set in the Preferences window, as a user does. */
static void LBPreferenceSteps(LBMainWindowController *controller) {
    [NSApp sendAction:@selector(showPreferences:) to:nil from:nil];
    LBSpin();
    NSWindow *preferences = nil;
    for (NSWindow *window in NSApp.windows) {
        if (window.isVisible && [window.windowController isKindOfClass:NSClassFromString(@"LBPreferencesController")]) preferences = window;
    }
    LBCheck(@"the Preferences window", preferences != nil, nil);
    if (!preferences) return;
    NSString *localeCurrency = [[NSLocale currentLocale] objectForKey:NSLocaleCurrencyCode] ?: @"EUR";
    User *there = [LBServerObjects([User class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(email)),
                                                                controller.store.user.email]) firstObject];
    LBCheck(@"a user who preferred no currency took this Mac's at sign-in, on the server too",
            [controller.store.user.currency isEqualToString:localeCurrency] && [there.currency isEqualToString:localeCurrency],
            [NSString stringWithFormat:@"here %@, there %@", controller.store.user.currency, there.currency]);
    NSString *zone = [NSTimeZone localTimeZone].name;
    LBCheck(@"and this Mac's time zone, as they had none", [there.timeZone isEqualToString:zone], there.timeZone);
    /* As first opened: the units the user has, shown. */
    NSPopUpButton *distance = (NSPopUpButton *)LBControl(preferences.contentView, @"distanceUnit");
    NSPopUpButton *volume = (NSPopUpButton *)LBControl(preferences.contentView, @"volumeUnit");
    LBCheck(@"a unit may be none: the first item is None", [distance.itemTitles.firstObject isEqualToString:@"None"]
                                                             && [volume.itemTitles.firstObject isEqualToString:@"None"],
            distance.itemTitles);
    User *user = controller.store.user;
    NSString *system = [[NSLocale currentLocale] objectForKey:NSLocaleMeasurementSystem];
    NSString *distanceCode = [system isEqualToString:@"U.S."] || [system isEqualToString:@"U.K."] ? @"mi" : @"km";
    NSString *volumeCode = [system isEqualToString:@"U.S."] ? @"gal (US)" : @"L";
    LBCheck(@"a user with no units took this Mac's at sign-in", [user.distanceUnit.code isEqualToString:distanceCode]
                && [user.volumeUnit.code isEqualToString:volumeCode],
            [NSString stringWithFormat:@"%@, %@ (%@)", user.distanceUnit.code, user.volumeUnit.code, system]);
    LBCheck(@"first opened: the user's units shown", user.distanceUnit && user.volumeUnit
                && [distance.titleOfSelectedItem isEqualToString:user.distanceUnit.lbTitle]
                && [volume.titleOfSelectedItem isEqualToString:user.volumeUnit.lbTitle],
            [NSString stringWithFormat:@"shown %@ and %@, the user's %@ and %@", distance.titleOfSelectedItem, volume.titleOfSelectedItem,
                                       user.distanceUnit.lbTitle, user.volumeUnit.lbTitle]);
    LBType(preferences, @"currencyUnit", @"eur");
    LBType(preferences, @"personName", @"Sam Driver");
    /* No Done (HIG): closed, as a user closes it, it saves. */
    LBCheck(@"no Done button: preferences take effect as changed", !LBControl(preferences.contentView, @"done"), nil);
    [preferences performClose:nil];
    LBSpin();
    LBCheck(@"saved and closed", !preferences.isVisible && !controller.lastError && !controller.store.context.hasChanges,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);
    LBCheck(@"the user's currency", [controller.store.user.currency isEqualToString:@"EUR"], controller.store.user.currency);
    there = [LBServerObjects([User class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(email)),
                                                          controller.store.user.email]) firstObject];
    LBCheck(@"the user's name, on the server", [there.personName isEqualToString:@"Sam Driver"], there.personName);
    /* Opened again: what was saved, shown. */
    [NSApp sendAction:@selector(showPreferences:) to:nil from:nil];
    LBSpin();
    NSTextField *name = (NSTextField *)LBControl(preferences.contentView, @"personName");
    LBCheck(@"opened again: the name saved, shown", preferences.isVisible && [name.stringValue isEqualToString:@"Sam Driver"],
            name.stringValue);
    [preferences close];
}

/* The objects of an entity the server has, as the predicate says. */
static NSArray *LBServerObjects(Class cls, NSPredicate *predicate) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = predicate;
    NSManagedObjectContext *there = LBServerContext();
    NSArray *objects = [there executeFetchRequest:fetch error:NULL] ?: @[];
    for (NSManagedObject *object in objects) [there refreshObject:object mergeChanges:NO];
    return objects;
}

/* Typed over the name a list's new row is ready with, as a user does. */
static void LBTypeInRow(NSWindow *window, NSString *what, NSString *text) {
    NSTextView *editor = (NSTextView *)window.firstResponder;
    BOOL editing = [editor isKindOfClass:[NSTextView class]];
    LBCheck([NSString stringWithFormat:@"%@ ready to be typed", what], editing, window.firstResponder);
    if (!editing) return;
    [editor selectAll:nil];
    [editor insertText:text replacementRange:NSMakeRange(NSNotFound, 0)];
    [window makeFirstResponder:nil];
    LBSpin();
}

/* The lists' screen's window, while it is the one shown. */
static NSWindow *LBListsWindow(void) {
    LBListsController *lists = [LBWorkspace current].lists;
    return lists.isShown ? lists.window : nil;
}

/* The sidebar's + chosen, New Asset…, as a user does: its sheet. */
static NSWindow *LBOpenNewAsset(NSWindow *window) {
    NSPopUpButton *add = (NSPopUpButton *)LBControl(window.contentView, @"sidebarAdd");
    NSInteger index = [add indexOfItemWithTitle:@"New Asset…"];
    LBCheck(@"the sidebar's + offers New Asset…", add && index > 0, add.itemTitles);
    if (index > 0) [add.menu performActionForItemAtIndex:index];
    LBSpin();
    NSWindow *sheet = [LBWorkspace current].assetSheet.panel;
    LBCheck(@"New Asset…'s sheet over the window (NewAsset.xib loaded, connected)", sheet && window.attachedSheet == sheet
                && LBControl(sheet.contentView, @"newAssetName") && LBControl(sheet.contentView, @"addNewAsset"),
            window.attachedSheet);
    return sheet;
}

/* Its fields typed (by identifier), its Meter chosen; Add. */
static void LBAddAsset(NSWindow *window, NSDictionary<NSString *, NSString *> *typed) {
    NSWindow *sheet = LBOpenNewAsset(window);
    if (!sheet) return;
    for (NSString *identifier in typed) {
        if ([identifier isEqualToString:@"newAssetMeter"]) LBChoose(sheet, identifier, typed[identifier]);
        else LBType(sheet, identifier, typed[identifier]);
    }
    /* LB_SCREENSHOT=file.png: the sheet, filled in, beside it (macOS). */
    if (getenv("LB_SCREENSHOT") && [typed[@"newAssetKind"] isEqualToString:@"Generator"]) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-new-asset.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    LBClick(sheet, @"addNewAsset");
    LBSpin();
    LBCheck(@"added: the sheet gone", !window.attachedSheet, [LBWorkspace current].assetSheet.problem);
}


/* The screen shown, as the user goes to it; its window. */
static NSWindow *LBShown(LBScreen *screen) {
    if (!screen.isShown) {
        [screen showWindow:nil];
        LBSpin();
    }
    return screen.window;
}

/* The users' own lists, written in their window: a kind of expense, a
   checklist of two questions, one any-of with two options, put in order;
   saved, and offered where a form picks from them. */
static void LBListSteps(LBMainWindowController *controller) {
    [NSApp sendAction:@selector(showExpenseKinds:) to:nil from:nil];
    LBSpin();
    NSWindow *lists = LBListsWindow();
    LBListsController *owner = [LBWorkspace current].lists;
    LBCheck(@"the lists' window, at the kinds of expense", lists && [owner.tabs.selectedTabViewItem.identifier isEqual:@"expenseKinds"], nil);
    if (!lists) return;
    LBClick(lists, @"addExpenseKind");
    LBTypeInRow(lists, @"a new kind", @"Car wash");
    LBCheck(@"a kind of expense named", [[owner.expenseKinds.selectedObjects.firstObject name] isEqualToString:@"Car wash"],
            owner.expenseKinds.selectedObjects);

    [owner.tabs selectTabViewItemWithIdentifier:@"checklists"];
    LBSpin();
    LBClick(lists, @"addChecklist");
    LBTypeInRow(lists, @"a new checklist", @"Monthly check");
    LBClick(lists, @"addQuestion");
    LBTypeInRow(lists, @"a new question", @"Are the tyres fine?");
    LBCheck(@"a question takes no options until it is any-of", !((NSButton *)LBControl(lists.contentView, @"addOption")).isEnabled, nil);
    LBClick(lists, @"addQuestion");
    LBTypeInRow(lists, @"another question", @"Which lights are out?");
    LBChoose(lists, @"answerKind", @"Any of");
    LBClick(lists, @"addOption");
    LBTypeInRow(lists, @"an option", @"Low beams");
    LBClick(lists, @"addOption");
    LBTypeInRow(lists, @"another option", @"High beams");
    LBType(lists, @"optionTask", @"Lamp replacement");
    LBClick(lists, @"moveQuestionUp");
    NSArray *texts = [owner.questions.arrangedObjects valueForKey:NSStringFromSelector(@selector(questionText))];
    LBCheck(@"the questions in the order put", [texts isEqualToArray:(@[ @"Which lights are out?", @"Are the tyres fine?" ])], texts);
    /* A measurement: in %, at least 80, else a battery wanted. */
    LBClick(lists, @"addQuestion");
    LBTypeInRow(lists, @"a measured question", @"Battery health");
    LBChoose(lists, @"answerKind", @"Measurement");
    LBType(lists, @"questionUnit", @"%");
    LBType(lists, @"questionLowerLimit", @"80");
    LBType(lists, @"questionLimitTask", @"Battery replacement");

    [owner.tabs selectTabViewItemWithIdentifier:@"exchangeRates"];
    LBSpin();
    LBClick(lists, @"addExchangeRate");
    LBTypeInRow(lists, @"a new rate's currency", @"USD");
    NSTableView *rates = owner.exchangeRatesTable;
    ExchangeRate *rate = owner.exchangeRates.selectedObjects.firstObject;
    [rates editColumn:[rates columnWithIdentifier:NSStringFromSelector(@selector(factor))]
                  row:(NSInteger)[owner.exchangeRates.arrangedObjects indexOfObjectIdenticalTo:rate] withEvent:nil select:YES];
    LBTypeInRow(lists, @"its factor", @"0.9");
    NSString *mine = controller.store.user.currency;
    LBCheck(@"a rate of today: 1 USD is worth 0.9 in the user's currency", [rate.baseCurrency isEqualToString:@"USD"]
                && [rate.quoteCurrency isEqualToString:mine] && [rate.factor isEqual:[NSDecimalNumber decimalNumberWithString:@"0.9"]],
            rate);
    LBMenuCommand(lists, @selector(save:));
    LBCheck(@"saved", !controller.lastError && !controller.store.context.hasChanges,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);

    /* A rate added, then Edit > Delete with its list focused: removed, as
       the - under the list removes it. */
    LBClick(lists, @"addExchangeRate");
    LBTypeInRow(lists, @"a rate to delete's currency", @"GBP");
    /* What was typed kept, then the list focused, as a click on it does. */
    [lists makeFirstResponder:nil];
    [lists makeFirstResponder:owner.exchangeRatesTable];
    LBCheck(@"the rates' list has the focus", lists.firstResponder == owner.exchangeRatesTable, lists.firstResponder);
    LBMenuCommand(lists, @selector(delete:));
    NSArray *left = [owner.exchangeRates.arrangedObjects valueForKey:NSStringFromSelector(@selector(baseCurrency))];
    LBCheck(@"Edit > Delete: the focused list's chosen row removed", ![left containsObject:@"GBP"] && [left containsObject:@"USD"], left);
    /* A rate added, then File > Revert to Saved: let go, no longer listed. */
    LBClick(lists, @"addExchangeRate");
    LBTypeInRow(lists, @"a rate to let go's currency", @"EUR");
    LBMenuCommand(lists, @selector(revertChanges:));
    NSArray *bases = [owner.exchangeRates.arrangedObjects valueForKey:NSStringFromSelector(@selector(baseCurrency))];
    LBCheck(@"Revert to Saved: the rate not saved let go, the saved one kept, the one listed",
            !controller.store.context.hasChanges && [bases isEqualToArray:@[ @"USD" ]], bases);

    NSString *name = NSStringFromSelector(@selector(name));
    LBCheck(@"the server has the kind",
            [LBServerObjects([ExpenseKind class], [NSPredicate predicateWithFormat:@"%K == %@", name, @"Car wash"]) count] == 1, nil);
    Checklist *kept = [LBServerObjects([Checklist class], [NSPredicate predicateWithFormat:@"%K == %@",
                                                                       NSStringFromSelector(@selector(checklistName)), @"Monthly check"])
        firstObject];
    NSArray<Question *> *questions = [kept.questions.allObjects
        sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:NSStringFromSelector(@selector(position)) ascending:YES] ]];
    LBCheck(@"and the checklist, the user's, its questions in order, the first any-of of two options",
            [kept.user.email isEqualToString:controller.store.user.email] && questions.count == 3
                && [questions[0].questionText isEqualToString:@"Which lights are out?"] && [questions[0].answerKind isEqualToString:LBAnyOf]
                && questions[0].options.count == 2 && [questions[1].answerKind isEqualToString:LBYesOrNo],
            kept);
    LBCheck(@"High beams calling for a lamp; Battery health measured in %, at least 80, else a battery",
            questions.count == 3 && [[questions[0].options valueForKey:@"task"] containsObject:@"Lamp replacement"]
                && [questions[2].answerKind isEqualToString:@"Measurement"] && [questions[2].measureUnit isEqualToString:@"%"]
                && LBIs(questions[2].lowerLimit, @"80") && [questions[2].task isEqualToString:@"Battery replacement"],
            questions.count == 3 ? questions[2] : questions);
    ExchangeRate *keptRate = [LBServerObjects([ExchangeRate class], [NSPredicate predicateWithFormat:@"%K == %@",
                                                                      NSStringFromSelector(@selector(baseCurrency)), @"USD"]) firstObject];
    LBCheck(@"and the rate", [keptRate.quoteCurrency isEqualToString:controller.store.user.currency]
                && [keptRate.factor isEqual:[NSDecimalNumber decimalNumberWithString:@"0.9"]],
            keptRate);
    [NSApp sendAction:@selector(showExchangeRates:) to:nil from:nil];
    LBSpin();
    LBCheck(@"saved, a rate is not typed over", ![owner tableView:owner.exchangeRatesTable shouldEditTableColumn:nil row:0], nil);
    [owner.exchangeRates setSelectionIndex:0];
    LBClick(lists, @"removeExchangeRate");
    LBCheck(@"nor removed: refused, and said", [owner.exchangeRates.arrangedObjects count] == 1
                && [controller.lastError.localizedDescription containsString:@"kept once saved"],
            controller.lastError);
    [[LBWorkspace current].lists close];
    NSPopUpButton *kinds = (NSPopUpButton *)LBControl(controller.window.contentView, @"scheduleExpenseKind");
    NSPopUpButton *checklists = (NSPopUpButton *)LBControl(controller.window.contentView, @"scheduleChecklist");
    LBCheck(@"a schedule's form offers both", [kinds indexOfItemWithTitle:@"Car wash"] >= 0
                && [checklists indexOfItemWithTitle:@"Monthly check"] >= 0,
            [[kinds itemTitles] arrayByAddingObjectsFromArray:[checklists itemTitles]]);
}

/* What each report would show, from the logbook as it is now. */
static void LBReportDataSteps(LBMainWindowController *controller, NSString *vehicleName) {
    LBReportData *data = [[LBReportData alloc] initWithContext:controller.context];
    Vehicle *vehicle = controller.vehicles.selectedObjects.firstObject;
    NSError *error = nil;
    NSArray *costs = [data costsByMonth:&error];
    NSDictionary *mine = nil;
    for (NSDictionary *row in costs) {
        if ([row[@"Vehicle"] isEqual:vehicleName]) mine = row;
    }
    LBCheck(@"costs by month: the vehicle's month, in the owner's currency", [mine[@"Currency"] isEqual:@"EUR"]
                && [mine[@"Total"] doubleValue] > 0, error ?: costs);
    NSArray *fillUps = [data fillUpsOfVehicle:vehicle error:&error];
    LBCheck(@"fuel: the fill-up, its unit's price", fillUps.count == 1 && [fillUps[0][@"Price"] doubleValue] == 1.5
                && [fillUps[0][@"Volume"] integerValue] == 40, error ?: fillUps);
    NSArray *records = [data recordsOfVehicle:vehicle from:[NSDate dateWithTimeIntervalSinceNow:-86400] to:[NSDate date]];
    LBCheck(@"logbook: today's records", records.count == 1 && [records[0][@"Kind"] isEqual:@"Fill-up"], records);
    LBCheck(@"none before", [data recordsOfVehicle:vehicle from:nil to:[NSDate dateWithTimeIntervalSinceNow:-86400 * 2]].count == 0,
            nil);
    NSString *json = [LBReportData JSONOfRows:fillUps];
    LBCheck(@"rows as JSON", [json hasPrefix:@"[{"] && [json containsString:@"\"Price\":1.5"], json);
}

/* A report picked in the Reports tab, as a user does; what its viewer
   rendered, as HTML's text. */
static NSString *LBShowReport(LBMainWindowController *controller, NSString *title) {
    LBReportsController *reports = controller.reports;
    NSInteger index = [reports.reportPicker indexOfItemWithTitle:title];
    LBCheck([NSString stringWithFormat:@"the Reports tab offers %@", title], index >= 0, reports.reportPicker.itemTitles);
    if (index < 0) return @"";
    [reports.reportPicker selectItemAtIndex:index];
    [reports.reportPicker sendAction:reports.reportPicker.action to:reports.reportPicker.target];
    LBSpin();
    NSData *html = [reports.viewer dataUsingBackendNamed:@"HTML"];
    LBCheck([NSString stringWithFormat:@"%@ shown, a page at least", title], reports.viewer.pageCount >= 1 && html.length > 0,
            @(reports.viewer.pageCount));
    return [[NSString alloc] initWithData:html ?: [NSData data] encoding:NSUTF8StringEncoding] ?: @"";
}

static void LBReportSteps(LBMainWindowController *controller) {
    NSTabView *tabs = (NSTabView *)LBControl(controller.window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"reports"];
    LBSpin();
    NSString *costs = LBShowReport(controller, @"Costs by Month");
    LBCheck(@"costs: the vehicle, its month's total in EUR", [costs containsString:@"Family Golf"] && [costs containsString:@"60.00"]
                && [costs containsString:@"EUR"], nil);
    NSString *fuel = LBShowReport(controller, @"Fuel");
    /* LB_SCREENSHOT=file.png: the Reports tab too, beside it (macOS). */
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-reports.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)controller.window.windowNumber, path].UTF8String);
    }
    LBCheck(@"fuel: the fill-up, a litre's price, the station", [fuel containsString:@"1.500"] && [fuel containsString:@"Shell"]
                && [fuel containsString:@"Family Golf"], nil);
    NSString *logbook = LBShowReport(controller, @"Logbook");
    LBCheck(@"logbook: the fill-up, by kind", [logbook containsString:@"Fill-up"] && [logbook containsString:@"By kind"], nil);
    [controller.reports.viewer setValue:@"2001-01-01" forParameter:@"To"];
    LBSpin();
    NSString *before = [[NSString alloc] initWithData:[controller.reports.viewer dataUsingBackendNamed:@"HTML"] ?: [NSData data]
                                             encoding:NSUTF8StringEncoding];
    LBCheck(@"logbook to a day long past: the fill-up asked for again, and not there", ![before containsString:@"Fill-up"]
                && [before containsString:@"By kind"], nil);
    NSString *maintenance = LBShowReport(controller, @"Maintenance");
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-maintenance.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)controller.window.windowNumber, path].UTF8String);
    }
    LBCheck(@"maintenance: each asset's reliability and upkeep, by class, failures by mode", [maintenance containsString:@"Family Golf"]
                && [maintenance containsString:@"Reliability"] && [maintenance containsString:@"MTBF"] && [maintenance containsString:@"On time"]
                && [maintenance containsString:@"Failures by mode"],
            nil);
    LBReportData *data = [[LBReportData alloc] initWithContext:controller.context];
    NSDictionary *golf = nil;
    for (NSDictionary *row in [data indicatorsOfAssetsFrom:nil to:nil]) {
        if ([row[@"Asset"] isEqual:@"Family Golf"]) golf = row;
    }
    LBCheck(@"maintenance: the Golf's row, its availability and its costs' currency", golf[@"Availability"] && golf[@"Backlog"], golf);
}

/* A day typed into a date field as its formatter says one: the model's
   day (UTC) as the calendar here has it. */
static void LBTypeDay(NSWindow *window, NSString *identifier, NSDate *day) {
    NSView *control = LBControl(window.contentView, identifier);
    /* A date picker (a day in UTC): set as a user's pick sets it, through
       its binding. */
    if ([control isKindOfClass:[NSDatePicker class]]) {
        NSDatePicker *picker = (NSDatePicker *)control;
        picker.dateValue = day;
        NSDictionary *bound = [picker infoForBinding:NSValueBinding];
        [bound[NSObservedObjectKey] setValue:day forKeyPath:bound[NSObservedKeyPathKey]];
        LBSpin();
        return;
    }
    NSTextField *field = (NSTextField *)control;
    /* A field of a model day itself, in UTC: the day as it is. */
    if (((NSDateFormatter *)field.formatter).timeZone.secondsFromGMT == 0) {
        LBType(window, identifier, [field.formatter stringForObjectValue:day] ?: @"");
        return;
    }
    NSCalendar *utc = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    NSDate *local = [[NSCalendar currentCalendar]
        dateFromComponents:[utc components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:day]];
    LBType(window, identifier, [field.formatter stringForObjectValue:local] ?: @"");
}

/* The reminder of the id among those the tab lists. */
static Reminder *LBListed(LBMainWindowController *controller, NSUUID *uuid) {
    for (Reminder *reminder in controller.remindersController.reminders.arrangedObjects) {
        if ([reminder.id isEqual:uuid]) return reminder;
    }
    return nil;
}

/* What the server has of a reminder. */
static Reminder *LBServerReminder(NSUUID *uuid) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Reminder class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)), uuid];
    Reminder *reminder = [[LBServerContext() executeFetchRequest:fetch error:NULL] firstObject];
    if (reminder) [LBServerContext() refreshObject:reminder mergeChanges:NO];
    return reminder;
}

static void LBChooseReminder(LBMainWindowController *controller, Reminder *reminder) {
    [controller.remindersController.reminders setSelectedObjects:reminder ? @[ reminder ] : @[]];
    LBSpin();
}

/* The Reminders tab, as a user: an oil change scheduled, and started; a
   service of it logged in the Records tab (warned while it has no
   odometer reading), which closes the reminder on the server and makes the
   next; the next moved, then cancelled for a replacement; a one-off set
   after the service, marked done by it. */
static void LBReminderSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    LBRemindersController *tab = controller.remindersController;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"reminders"];
    LBSpin();
    LBClick(window, @"newSchedule");
    LBCheck(@"New Schedule shows its form, the model's SetUpSchedule", [tab.forms.selectedTabViewItem.identifier isEqual:@"schedule"]
                && [tab.scheduleForm.session.form.name isEqualToString:@"SetUpSchedule"],
            tab.scheduleForm.session.form.name);
    LBType(window, @"scheduleTask", @"Oil change");
    LBType(window, @"scheduleEveryValue", @"15000");
    LBType(window, @"scheduleEveryUnit", @"km");
    LBType(window, @"scheduleMonths", @"12");
    LBClick(window, @"scheduleSave");
    Schedule *schedule = [tab.schedules.arrangedObjects firstObject];
    LBCheck(@"the schedule saved and listed: 15000 km or 12 months",
            [tab.schedules.arrangedObjects count] == 1 && [schedule.task isEqualToString:@"Oil change"] && !controller.lastError
                && [tab.forms.selectedTabViewItem.identifier isEqual:@"none"],
            controller.lastError ?: schedule.lbEvery);
    NSUUID *firstID = schedule.id ? LBNamedUUID([@"start of " stringByAppendingString:schedule.id.UUIDString.lowercaseString]) : nil;
    Reminder *first = LBListed(controller, firstID);
    /* Started today as the owner's day is (their time zone, this Mac's):
       not UTC's, which is another day for hours after midnight. */
    LBCheck(@"started on the server: its first reminder listed, due 12 months on and at the fill-up's distance plus 15000 km",
            first && first.lb_isOpen && [first.dueDate isEqualToDate:LBAddMonths(LBOwnerDay(kept, [NSDate date]), 12)]
                && first.dueMileageQuantity.integerValue == 27345 && [first.lbStatus isEqualToString:@"Open"],
            first ? first.lbDue : tab.reminders.arrangedObjects);
    LBCheck(@"the schedule's next due shown", [schedule.lbNextDue isEqualToString:first.lbDue], schedule.lbNextDue);

    /* A service of the task, logged as any record. */
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    NSPopUpButton *add = (NSPopUpButton *)LBControl(window.contentView, @"addRecord");
    NSMenuItem *serviceItem = [add itemAtIndex:(NSInteger)[[Record lbKinds] indexOfObject:NSStringFromClass([Service class])] + 1];
    [NSApp sendAction:serviceItem.action to:serviceItem.target from:serviceItem];
    LBSpin();
    Service *service = controller.records.selectedObjects.firstObject;
    LBCheck(@"a new service, its form shown", [service isKindOfClass:[Service class]]
                && [controller.recordForms.selectedTabViewItem.identifier isEqual:@"Service"], service);
    LBType(window, @"ServiceGarage", @"Garage Müller");
    NSButton *dated = (NSButton *)LBControl(window.contentView, @"ServiceTimestampHas");
    NSView *dateField = LBControl(window.contentView, @"ServiceTimestamp");
    LBCheck(@"an optional date: no ✱, its hint its tip",
            dated && ![controller.fieldIssues requiredMarkOf:dateField] && LBHintAt(controller.fieldIssues, dateField).length,
            LBHintAt(controller.fieldIssues, dateField));
    /* The kinds of service, the model's (every store starts with them):
       no kind of expense, nor a fill-up's 'Fuel'. */
    NSPopUpButton *kinds = (NSPopUpButton *)LBControl(window.contentView, @"ServiceKind");
    NSMutableArray *offered = [NSMutableArray array];
    for (NSMenuItem *item in kinds.itemArray) {
        if (item.representedObject) [offered addObject:item.title];
    }
    LBCheck(@"a service's types are the model's four (EN 13306)", [[NSSet setWithArray:offered] isEqualToSet:[NSSet setWithArray:(@[ @"Preventive, predetermined", @"Preventive, condition-based", @"Corrective, immediate", @"Corrective, deferred" ])]], [kinds itemTitles]);
    LBChoose(window, @"ServiceKind", @"Preventive, predetermined");
    NSPopUpButton *serviceState = (NSPopUpButton *)LBControl(window.contentView, @"ServiceState");
    LBCheck(@"its State: Done, entered after the fact; the model's states offered", [serviceState.titleOfSelectedItem isEqualToString:@"Done"]
                && [serviceState indexOfItemWithTitle:@"Planned"] >= 0 && [serviceState indexOfItemWithTitle:@"Closed"] >= 0,
            [serviceState itemTitles]);
    LBClick(window, @"addServiceItem");
    ServiceItem *item = controller.serviceItems.selectedObjects.firstObject;
    LBCheck(@"an item of it", item && item.service == service, item);
    LBType(window, @"ServiceItemTask", @"Oil change");
    LBType(window, @"ServiceItemCost", @"50");
    NSTextField *itemCurrency = (NSTextField *)LBControl(window.contentView, @"ServiceItemCostCurrency");
    LBCheck(@"its task and cost typed, the cost in the service's currency, shown beside it, not to be changed",
            [item.task isEqualToString:@"Oil change"] && item.costAmount.integerValue == 50 && [item.costCurrency isEqualToString:service.currency]
                && [itemCurrency.stringValue isEqualToString:service.currency] && !itemCurrency.isEditable,
            [NSString stringWithFormat:@"%@ %@ %@ %@", item.task, item.costAmount, item.costCurrency, itemCurrency.stringValue]);
    /* Its labour: an hour and a half, the user's own. */
    LBClick(window, @"addLabour");
    Labour *labour = service.labours.anyObject;
    LBCheck(@"a labour of it", labour != nil, service.labours);
    LBTypeInCell(window, @"ServiceLaboursTable", 0, @"1.5");
    LBTypeInCell(window, @"ServiceLaboursTable", 1, @"30");
    LBChoose(window, @"ServiceLabourWorker", controller.store.user.lbTitle);
    LBCheck(@"with no odometer reading yet, a warning that no next reminder would be made",
            [controller reminderWarnings].count == 1 && [[controller reminderWarnings].firstObject.localizedDescription containsString:@"Oil change"],
            [controller reminderWarnings]);
    LBType(window, @"ServiceMileageValue", @"13000");
    LBType(window, @"ServiceMileageUnit", @"km");
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"the service saved", !controller.store.context.hasChanges && !controller.lastError,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);
    ServiceItem *keptItem = [LBServerObjects([ServiceItem class], [NSPredicate predicateWithFormat:@"service.id == %@", service.id]) firstObject];
    LBCheck(@"its item the server's: 50 in the service's currency", LBIs(keptItem.costAmount, @"50") && [keptItem.costCurrency isEqualToString:service.currency],
            [NSString stringWithFormat:@"%@ %@", keptItem.costAmount, keptItem.costCurrency]);
    Labour *keptLabour = [LBServerObjects([Labour class], [NSPredicate predicateWithFormat:@"service.id == %@", service.id]) firstObject];
    LBCheck(@"its labour the server's: 1.5 h, by the user, 30 in the service's currency", LBIs(keptLabour.workTime, @"1.5")
                && [keptLabour.worker.email isEqualToString:controller.store.user.email] && LBIs(keptLabour.labourCostAmount, @"30")
                && [keptLabour.labourCostCurrency isEqualToString:service.currency],
            [NSString stringWithFormat:@"%@ by %@, %@ %@", keptLabour.workTime, keptLabour.worker.email, keptLabour.labourCostAmount,
                                       keptLabour.labourCostCurrency]);
    [tabs selectTabViewItemWithIdentifier:@"reminders"];
    LBSpin();
    NSUUID *nextID = LBNamedUUID([@"next of " stringByAppendingString:firstID.UUIDString.lowercaseString]);
    Reminder *next = LBListed(controller, nextID);
    LBCheck(@"the reminder shows done by the service, closed on the server as it saved",
            [first.lbStatus hasPrefix:@"Done"] && [first.lbStatus hasSuffix:@"by Service"] && [first.event.id isEqual:service.id]
                && first.doneMileageQuantity.integerValue == 13000,
            first.lbStatus);
    LBCheck(@"and the next appears, open, due from the service", next && next.lb_isOpen && next.dueMileageQuantity.integerValue == 28000
                && [tab.reminders.arrangedObjects firstObject] == next,
            next ? next.lbDue : tab.reminders.arrangedObjects);

    /* Moved a month on. */
    LBChooseReminder(controller, next);
    LBClick(window, @"reschedule");
    LBCheck(@"Reschedule shows the model's RescheduleReminder, from where it is due",
            [tab.rescheduleForm.session.form.name isEqualToString:@"RescheduleReminder"]
                && [[tab.rescheduleForm valueForKey:@"toDate"] isEqualToDate:next.dueDate],
            [tab.rescheduleForm valueForKey:@"toDate"]);
    NSDate *was = next.dueDate;
    NSDate *moved = LBAddMonths(was, 1);
    LBTypeDay(window, @"rescheduleDate", moved);
    LBType(window, @"rescheduleNote", @"away");
    LBClick(window, @"rescheduleSave");
    Rescheduling *move = [tab.reschedulings.arrangedObjects firstObject];
    LBCheck(@"rescheduled: due a month on, the move listed with what it was due on and is due on now", [next.dueDate isEqualToDate:moved]
                && [tab.reschedulings.arrangedObjects count] == 1 && [move.fromDate isEqualToDate:was] && [move.toDate isEqualToDate:moved]
                && [move.note isEqualToString:@"away"]
                && !controller.lastError,
            controller.lastError ?: next.lbDue);
    LBCheck(@"the server has the move", LBServerReminder(nextID).reschedulings.count == 1, nil);

    /* Cancelled, replaced. */
    LBChooseReminder(controller, next);
    LBClick(window, @"cancelReminder");
    LBClick(window, @"cancelReplace");
    NSDate *replacementDue = LBAddMonths(LBDay([NSDate date]), 2);
    LBTypeDay(window, @"cancelReplacementDate", replacementDue);
    LBClick(window, @"cancelSave");
    NSUUID *replacementID = LBNamedUUID([@"replacement of " stringByAppendingString:nextID.UUIDString.lowercaseString]);
    Reminder *replacement = LBListed(controller, replacementID);
    LBCheck(@"cancelled, and a replacement listed, open, from the schedule",
            [next.lbStatus hasPrefix:@"Cancelled"] && replacement.lb_isOpen && replacement.replaced == next
                && replacement.schedule == schedule && [replacement.dueDate isEqualToDate:replacementDue],
            controller.lastError ?: next.lbStatus);

    LBCheck(@"the reminder's warning gone once read", [controller reminderWarnings].count == 0, [controller reminderWarnings]);

    /* A one-off, set after the service, marked done by it. */
    LBClick(window, @"newReminder");
    LBType(window, @"reminderTask", @"Oil change");
    LBTypeDay(window, @"reminderDate", LBAddMonths(LBDay([NSDate date]), 1));
    LBClick(window, @"reminderSave");
    Reminder *oneOff = nil;
    for (Reminder *reminder in tab.reminders.arrangedObjects) {
        if (!reminder.schedule) oneOff = reminder;
    }
    LBCheck(@"a one-off saved, open", oneOff.lb_isOpen && !controller.lastError, controller.lastError ?: tab.reminders.arrangedObjects);
    LBChooseReminder(controller, oneOff);
    LBClick(window, @"markDone");
    NSPopUpButton *events = (NSPopUpButton *)LBControl(window.contentView, @"doneEvent");
    LBCheck(@"Mark Done offers the service, and no by hand", events.numberOfItems == 1 && [[[tab.doneForm valueForKey:@"event"] id] isEqual:service.id]
                && [tab.doneForm.session.form.name isEqualToString:@"MarkReminderDone"],
            events.itemTitles);
    LBClick(window, @"doneSave");
    LBCheck(@"marked done by the service", [oneOff.lbStatus hasPrefix:@"Done"] && [oneOff.event.id isEqual:service.id] && !controller.lastError,
            controller.lastError ?: oneOff.lbStatus);
    Reminder *onServer = LBServerReminder(oneOff.id);
    LBCheck(@"the server has it done by the service", onServer.doneAt && [onServer.event.id isEqual:service.id], onServer);

    /* The schedule changed: another task, every 6 months. Not in place: a
       new schedule goes on from it, listed instead; its open reminder, a
       replacement (touched), is cancelled and the new one started. */
    [tab.schedules setSelectedObjects:@[ schedule ]];
    LBSpin();
    LBClick(window, @"editSchedule");
    NSTextField *task = (NSTextField *)LBControl(window.contentView, @"changeTask");
    LBCheck(@"Edit Schedule shows it in its form, the model's ChangeSchedule, and asks no last done",
            [tab.forms.selectedTabViewItem.identifier isEqual:@"change"] && [task.stringValue isEqualToString:@"Oil change"]
                && [tab.changeForm.session.form.name isEqualToString:@"ChangeSchedule"] && !LBControl(window.contentView, @"changeDate"),
            task.stringValue);
    LBClick(window, @"changeChecklistEdit");
    NSWindow *lists = LBListsWindow();
    LBCheck(@"Edit… beside the checklists shows them", lists
                && [[LBWorkspace current].lists.tabs.selectedTabViewItem.identifier isEqual:@"checklists"],
            nil);
    [[LBWorkspace current].lists close];
    [controller.workspace showLogbook];
    LBType(window, @"changeTask", @"Oil and filter");
    LBType(window, @"changeMonths", @"6");
    LBClick(window, @"changeSave");
    Schedule *changed = [tab.schedules.arrangedObjects firstObject];
    LBCheck(@"changed: a new schedule going on from it, listed instead, the old one as it was",
            [tab.schedules.arrangedObjects count] == 1 && changed != schedule && changed.continued == schedule
                && [changed.task isEqualToString:@"Oil and filter"] && changed.duration == 6 && changed.intervalQuantity.integerValue == 15000
                && [schedule.task isEqualToString:@"Oil change"] && schedule.duration == 12 && !controller.lastError
                && [tab.forms.selectedTabViewItem.identifier isEqual:@"none"],
            controller.lastError ?: [tab.schedules.arrangedObjects valueForKey:NSStringFromSelector(@selector(lbWork))]);
    Reminder *wasOpen = LBServerReminder(replacementID);
    Reminder *nowOpen = nil;
    for (Reminder *reminder in tab.reminders.arrangedObjects) {
        if (reminder.schedule == changed && reminder.lb_isOpen) nowOpen = reminder;
    }
    LBCheck(@"its open reminder, touched, cancelled today; the new one started, due 6 months on from where that was counted from",
            wasOpen.cancelDate && [wasOpen.schedule.id isEqual:schedule.id] && nowOpen
                && [nowOpen.dueDate isEqualToDate:LBAddMonths(wasOpen.countedFromDate, 6)],
            nowOpen ? nowOpen.lbDue : wasOpen.lbStatus);
    Schedule *there = [LBServerObjects([Schedule class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)),
                                                                      changed.id]) firstObject];
    LBCheck(@"the server has it, going on from the old one", [there.continued.id isEqual:schedule.id] && there.duration == 6, there);
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-reminders.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
}

/* A record of the Add menu's kind, added as a user adds one: chosen, its
   form shown. */
static Record *LBAddRecord(LBMainWindowController *controller, Class kind) {
    NSWindow *window = controller.window;
    NSPopUpButton *add = (NSPopUpButton *)LBControl(window.contentView, @"addRecord");
    NSMenuItem *item = [add itemAtIndex:(NSInteger)[[Record lbKinds] indexOfObject:NSStringFromClass(kind)] + 1];
    [NSApp sendAction:item.action to:item.target from:item];
    LBSpin();
    Record *record = controller.records.selectedObjects.firstObject;
    LBCheck([NSString stringWithFormat:@"a new %@, its form shown", [Record lbKindOfEntityNamed:NSStringFromClass(kind)]],
            [record isKindOfClass:kind] && [controller.recordForms.selectedTabViewItem.identifier isEqual:NSStringFromClass(kind)], record);
    /* The tab is the model's form of it (Record<Kind>), not the record. */
    LBFormValues *form = controller.chosenRecords[NSStringFromClass(kind)];
    NSString *named = [@"Record" stringByAppendingString:NSStringFromClass(kind)];
    LBCheck([NSString stringWithFormat:@"its tab the model's %@", named],
            [form isKindOfClass:[LBFormValues class]] && [form.session.form.name isEqualToString:named] && form.object == record,
            form);
    return record;
}

/* Saved as a user saves, and what the server has of the record. */
static id LBSaved(LBMainWindowController *controller, Record *record, NSString *what) {
    LBMenuCommand(controller.window, @selector(save:));
    LBCheck(what, !controller.store.context.hasChanges && !controller.lastError,
            controller.lastError.localizedRecoverySuggestion ?: controller.lastError);
    LBCheck(@"still the one chosen", [controller.records.selectedObjects isEqualToArray:@[ record ]], controller.records.selectedObjects);
    return [LBServerObjects([record class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)), record.id])
        firstObject];
}

static void LBChooseRecord(LBMainWindowController *controller, Record *record) {
    [controller.records setSelectedObjects:@[ record ]];
    LBSpin();
}

static BOOL LBIs(NSDecimalNumber *number, NSString *value) {
    return number && [number compare:[NSDecimalNumber decimalNumberWithString:value]] == NSOrderedSame;
}

/* Every kind of record the Add menu offers, as a user: added, its form
   filled in, saved; then corrected, and saved again. The server has each
   as typed. An income for a trip, an inspection's answers, a fill-up
   charged in another currency, a file attached and removed, a record
   removed. */
/* The window as drawn, written as a TIFF named so into the folder
   LB_SNAPSHOTS names, when it names one: to look at, and for the docs. */
static void LBSnapshot(NSWindow *window, NSString *name) {
    NSString *folder = [NSProcessInfo processInfo].environment[@"LB_SNAPSHOTS"];
    if (!folder.length) return;
    /* The frame view: it draws the window's background, which the
       content's text is drawn over. */
    NSView *view = [window.contentView superview] ?: window.contentView;
    NSBitmapImageRep *image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
    [[image TIFFRepresentation] writeToFile:[folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"tiff"]]
                                 atomically:YES];
    /* On macOS also as the window server shows it, the window alone
       (layer-backed controls, such as the tabs' segments, draw only there). */
    if ([[NSFileManager defaultManager] isExecutableFileAtPath:@"/usr/sbin/screencapture"]) {
        NSString *png = [folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]];
        system([NSString stringWithFormat:@"/usr/sbin/screencapture -x -o -l %ld '%@'", (long)window.windowNumber, png].UTF8String);
    }
}

static NSDecimalNumber *LBN10(void) {
    return [NSDecimalNumber decimalNumberWithString:@"10"];
}

/* The stock's screen's window, while it is the one shown. */
static NSWindow *LBStockWindow(void) {
    LBStockWindowController *stock = [LBWorkspace current].stock;
    return stock.isShown ? stock.window : nil;
}

/* What the server has of the class whose key is the object's. */
static id LBServerOf(NSManagedObject *object) {
    return [LBServerObjects([object class], [NSPredicate predicateWithFormat:@"id == %@", [object valueForKey:@"id"]]) firstObject];
}

/* The stock window's opened window of the class, shown. */
static id LBOpened(LBStockWindowController *stock, Class cls) {
    LBSpin();
    LBStockEditor *editor = [stock windowOfClass:cls];
    LBCheck([NSString stringWithFormat:@"a %@ open", NSStringFromClass(cls)], editor.isShown, nil);
    return editor;
}

/* Saved, as a user does, and nothing refused. */
static BOOL LBSavedIn(LBStockEditor *editor, NSString *what) {
    LBMenuCommand(editor.window, @selector(save:));
    BOOL saved = !editor.context.hasChanges && !editor.lastError;
    LBCheck(what, saved, editor.lastError.localizedRecoverySuggestion ?: editor.lastError);
    return saved;
}

/* Typed into a cell of a table's chosen row, as a user does: the cell
   edited, its text typed over. */
static void LBTypeInCell(NSWindow *window, NSString *table, NSInteger column, NSString *text) {
    NSTableView *view = (NSTableView *)LBControl(window.contentView, table);
    NSInteger row = view.selectedRow;
    LBCheck([NSString stringWithFormat:@"a row chosen in %@", table], view && row >= 0, nil);
    if (!view || row < 0) return;
    [view editColumn:column row:row withEvent:nil select:YES];
    LBTypeInRow(window, [NSString stringWithFormat:@"%@'s cell", table], text);
}

/* The catalog's settings, in their window (docs/STOCK.md): its name,
   currency, prefix and size unit; a warehouse with two shelves; a
   category; a supplier and a customer, its address typed before anything
   is saved (the new contact and its new address refer to each other, sent
   in one change set). Saved, the server's, and the stock window told. */
/* The settings' page of that identifier chosen in the sidebar, under the
   catalog's row: shown alone, the sidebar's row titled so, and the other
   pages' controls not shown. */
static void LBSettingsPage(LBCatalogSettingsWindowController *settings, NSString *page, NSString *title) {
    LBWorkspace *workspace = [LBWorkspace current];
    NSOutlineView *sidebar = workspace.sidebar;
    NSInteger row = -1;
    for (NSInteger r = 0; r < sidebar.numberOfRows; r++) {
        id item = [sidebar itemAtRow:r];
        if ([[item valueForKey:@"title"] isEqual:title] && [[item valueForKey:@"tab"] isEqual:page]
            && [[[item valueForKey:@"object"] objectID] isEqual:settings.catalog.objectID]) row = r;
    }
    LBCheck([NSString stringWithFormat:@"the sidebar has %@ under the catalog", title], row >= 0, nil);
    if (row < 0) return;
    [sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    LBSpin();
    NSView *other = LBControl(settings.window.contentView, [page isEqual:@"settings"] ? @"addWarehouse" : @"catalogName");
    LBCheck([NSString stringWithFormat:@"%@ chosen in the sidebar: its page shown alone, the row chosen", title],
            workspace.shownScreen == settings && [settings.tabs.selectedTabViewItem.identifier isEqual:page] && sidebar.selectedRow == row && !other,
            [NSString stringWithFormat:@"shown %@, page %@, row %ld (%ld), another page's control %@", workspace.shownScreen,
                                       settings.tabs.selectedTabViewItem.identifier, (long)sidebar.selectedRow, (long)row, other]);
}

static void LBStockSettingsSteps(LBStockWindowController *stock, LBCatalogSettingsWindowController *settings) {
    NSWindow *window = settings.window;
    settings.quiet = YES;
    LBType(window, @"catalogName", @"Corner Workshop");
    LBType(window, @"catalogCurrency", @"USD");
    LBType(window, @"catalogPrefix", @"GAR");
    LBChoose(window, @"catalogSizeUnit", @"cm");
    /* Its pages, each a row of the sidebar under the catalog: chosen
       there (as they are here), each shown alone. */
    LBSettingsPage(settings, @"warehouses", @"Warehouses");
    LBClick(window, @"addWarehouse");
    LBTypeInRow(window, @"the warehouse's name", @"Garage");
    LBClick(window, @"addLocation");
    LBTypeInRow(window, @"a location's name", @"Shelf A");
    LBClick(window, @"addLocation");
    /* A sync done while its name is typed (one every minute, and after
       saves): the row stays being typed into. */
    if (LBAppStore.local) [[NSNotificationCenter defaultCenter] postNotificationName:LBLocalStoreDidSyncNotification object:LBAppStore.local];
    LBSpin();
    LBTypeInRow(window, @"a location's name, a sync done meanwhile,", @"Shelf B");
    LBSettingsPage(settings, @"categories", @"Categories");
    LBClick(window, @"addCategory");
    LBTypeInRow(window, @"the category's name", @"Fasteners");
    LBSettingsPage(settings, @"contacts", @"Contacts");
    LBClick(window, @"addContact");
    LBTypeInRow(window, @"the contact's name", @"Parts Ltd");
    /* Its Supplier box ticked, as a click in the table's cell does. */
    [settings.contactList.selectedObjects.firstObject setValue:@YES forKey:@"lb_isSupplier"];
    LBClick(window, @"addContact");
    LBTypeInRow(window, @"the contact's name", @"Bob's Garage");
    /* Its Customer box ticked as its binding does it (KVC, the contact
       observed by the table): one customer, his, and the box ticked. */
    Contact *bob = settings.contactList.selectedObjects.firstObject;
    [bob setValue:@YES forKey:@"lb_isCustomer"];
    LBSpin();
    NSArray *customers = [settings.catalog.managedObjectContext executeFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Customer"] error:NULL];
    customers = [customers filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"catalog == %@ AND isDeleted == NO", settings.catalog]];
    LBCheck(@"Customer ticked: one customer, Bob's, the box ticked", customers.count == 1 && [customers.firstObject contact] == bob && bob.lb_isCustomer,
            [NSString stringWithFormat:@"%lu customers, of %@; same contact %d, his ticked %d, his customer %@", (unsigned long)customers.count,
                                       [customers valueForKeyPath:@"contact.contactName"], [customers.firstObject contact] == bob, bob.lb_isCustomer,
                                       bob.customer]);
    LBType(window, @"contactShipTo", @"1 Yard Lane");
    LBSavedIn(settings, @"the settings saved");
    Catalog *kept = LBServerOf(settings.catalog);
    NSMutableArray *places = [NSMutableArray array];
    for (Warehouse *warehouse in kept.warehouses) {
        for (Location *place in warehouse.locations) [places addObject:place.lbTitle];
    }
    [places sortUsingSelector:@selector(compare:)];
    LBCheck(@"the server has its name, currency, prefix, size unit, warehouses and locations",
            [kept.catalogName isEqualToString:@"Corner Workshop"] && [kept.currency isEqualToString:@"USD"]
                && [kept.documentPrefix isEqualToString:@"GAR"] && [kept.sizeUnit.code isEqualToString:@"cm"]
                && [places isEqualToArray:@[ @"Garage / Shelf A", @"Garage / Shelf B", @"Main / Default" ]],
            places);
    LBCheck(@"its category", [[kept.categories.anyObject categoryName] isEqualToString:@"Fasteners"], kept.categories);
    Contact *bobs = nil, *parts = nil;
    for (Contact *contact in kept.contacts) {
        if ([contact.contactName isEqualToString:@"Bob's Garage"]) bobs = contact;
        if ([contact.contactName isEqualToString:@"Parts Ltd"]) parts = contact;
    }
    LBCheck(@"its contacts: a supplier, a customer", parts.supplier && !parts.customer && bobs.customer,
            [NSString stringWithFormat:@"%@ %@", parts, bobs]);
    LBCheck(@"the customer shipped to 1 Yard Lane", [bobs.shippingAddress.addressLines isEqualToString:@"1 Yard Lane"],
            bobs.shippingAddress);
    LBCheck(@"the stock window told: it lists the catalog by its new name", [stock.catalog.catalogName isEqualToString:@"Corner Workshop"],
            stock.catalog.catalogName);
    [settings close];
}

/* A new item, in its window, named so, saved: its window. */
static LBStockItemWindowController *LBAddStockItem(LBStockWindowController *stock, NSString *name) {
    LBClick(LBShown(stock), @"addItem");
    LBStockItemWindowController *card = LBOpened(stock, [LBStockItemWindowController class]);
    card.quiet = YES;
    LBType(card.window, @"itemNameField", name);
    LBSavedIn(card, [NSString stringWithFormat:@"%@ added and saved", name]);
    return card;
}

/* Stock moved in the item's window, as a user does: how many typed, the
   reason chosen, the button clicked. */
static void LBMoveStock(LBStockItemWindowController *card, NSString *button, NSString *quantity, NSString *reason) {
    [card.cardTabs selectTabViewItemWithIdentifier:@"stock"];
    LBSpin();
    if (reason) LBChoose(card.window, @"stockReason", reason);
    LBTypeStaying(card.window, @"stockQuantity", quantity);
    LBClick(card.window, button);
}

/* The item's tables, as a user fills them: the supplier item made by
   choosing the supplier, its SKU, cost, pack and minimum typed; a code
   added; its weight and size; a reorder rule at Garage, due. Each saved,
   and the server's. */
static void LBStockCardSteps(LBStockItemWindowController *card) {
    NSWindow *window = card.window;
    StockItem *bolt = card.item;
    [card.cardTabs selectTabViewItemWithIdentifier:@"suppliers"];
    LBSpin();
    SupplierItem *bought = card.supplierItems.firstObject;
    LBCheck(@"its supplier item listed, preferred", card.supplierItems.count == 1 && bought.lb_isPreferred, card.supplierItems);
    [card.supplierItemList setSelectedObjects:bought ? @[ bought ] : @[]];
    LBTypeInCell(window, @"supplierItemsTable", 1, @"PL-778");
    LBTypeInCell(window, @"supplierItemsTable", 3, @"0.2");
    LBTypeInCell(window, @"supplierItemsTable", 5, @"50");
    LBTypeInCell(window, @"supplierItemsTable", 6, @"100");
    LBSavedIn(card, @"its supplier item saved");
    NSPredicate *ofBolt = [NSPredicate predicateWithFormat:@"stockItem.id == %@", bolt.id];
    SupplierItem *keptBought = [LBServerObjects([SupplierItem class], ofBolt) firstObject];
    LBCheck(@"the server has their SKU, PL-778, at 0.2 USD, in packs of 50, at least 100",
            [keptBought.supplierSKU isEqualToString:@"PL-778"] && LBIs(keptBought.supplierCostAmount, @"0.2")
                && [keptBought.supplierCostCurrency isEqualToString:@"USD"] && LBIs(keptBought.packSize, @"50")
                && LBIs(keptBought.minimumOrder, @"100"),
            keptBought);

    [card.cardTabs selectTabViewItemWithIdentifier:@"codes"];
    LBSpin();
    LBClick(window, @"addItemCode");
    LBTypeInRow(window, @"the code", @"4006381333931");
    LBSavedIn(card, @"its code saved");
    ItemCode *keptCode = [LBServerObjects([ItemCode class], ofBolt) firstObject];
    LBCheck(@"its code, a GTIN, the server's", [keptCode.codeText isEqualToString:@"4006381333931"] && [keptCode.codeKind isEqualToString:@"GTIN"],
            keptCode);

    /* Its maintenance plan: a task every 6 months, typed in its row; its
       inspector's checklist and unit choices there. */
    [card.cardTabs selectTabViewItemWithIdentifier:@"plan"];
    LBSpin();
    LBClick(window, @"addPlanTask");
    LBTypeInRow(window, @"the plan's task", @"Grease");
    LBTypeInCell(window, @"planTasksTable", 3, @"6");
    LBSavedIn(card, @"its plan task saved");
    PlanTask *keptPlan = [LBServerObjects([PlanTask class], ofBolt) firstObject];
    LBCheck(@"its plan: Grease every 6 months, the server's; the plan page's inspector, a checklist and a unit to choose",
            [keptPlan.task isEqualToString:@"Grease"] && keptPlan.duration == 6 && !keptPlan.checklist
                && LBControl(card.inspectorPages, @"planTaskChecklist") && LBControl(card.inspectorPages, @"planTaskUnit"),
            [NSString stringWithFormat:@"%@ %d", keptPlan.task, keptPlan.duration]);

    [card.cardTabs selectTabViewItemWithIdentifier:@"size"];
    LBSpin();
    LBType(window, @"itemWeight", @"10");
    LBChoose(window, @"itemWeightUnit", @"g");
    NSDictionary *sizes = @{ @"itemLength": @"5", @"itemWidth": @"1", @"itemHeight": @"1" };
    for (NSString *size in sizes) {
        LBType(window, size, sizes[size]);
        LBChoose(window, [size stringByAppendingString:@"Unit"], @"cm");
    }
    LBSavedIn(card, @"its weight and size saved");
    StockItem *keptBolt = LBServerOf(bolt);
    LBCheck(@"its weight, 10 g, and size, 5 x 1 x 1 cm, the server's", LBIs(keptBolt.weightQuantity, @"10")
                && [keptBolt.weightWeightUnit.code isEqualToString:@"g"] && LBIs(keptBolt.lengthQuantity, @"5")
                && [keptBolt.heightSizeUnit.code isEqualToString:@"cm"],
            keptBolt.weightQuantity);

    [card.cardTabs selectTabViewItemWithIdentifier:@"reorder"];
    LBSpin();
    LBClick(window, @"addReorderRule");
    LBTypeInRow(window, @"the reorder point", @"30");
    LBTypeInCell(window, @"reorderRulesTable", 2, @"100");
    LBSavedIn(card, @"its reorder rule saved");
    ReorderRule *rule = card.reorderRules.firstObject;
    LBCheck(@"a reorder rule at Garage, below 30 up to 100: due, as the server worked it out",
            [rule.warehouse.warehouseName isEqualToString:@"Garage"] && LBIs(rule.reorderPoint, @"30") && rule.isDue,
            rule);
}

/* Go > Tasks, shown, as a user chooses it. */
static LBTasksWindowController *LBTasksWindow(void) {
    [NSApp sendAction:@selector(showTasks:) to:nil from:nil];
    LBSpin();
    LBTasksWindowController *tasks = [LBWorkspace current].tasks;
    return tasks.isShown ? tasks : nil;
}

/* The names of the open tasks about the order, once they are as expected
   (the server's engine works after each save), or 5 s on: the list asked
   again, as Refresh does. */
static NSArray<NSString *> *LBTasksOf(LBTasksWindowController *tasks, NSManagedObject *order, NSArray<NSString *> *expected) {
    NSString *key = [[order valueForKey:@"id"] UUIDString];
    NSArray<NSString *> *names = nil;
    /* Gone to Tasks, as a user goes, and Back to where they were after. */
    LBWorkspace *workspace = [LBWorkspace current];
    LBScreen *was = workspace.shownScreen;
    /* Nothing of its own to save: File's Save and Revert to Saved not
       enabled there. */
    NSWindow *shownIn = LBShown(tasks);
    for (NSMenuItem *top in NSApp.mainMenu.itemArray) {
        for (NSMenuItem *item in top.submenu.itemArray) {
            if (!LBSameSelector(item.action, @selector(save:)) && !LBSameSelector(item.action, @selector(revertChanges:))) continue;
            /* As the menu asks the window's controller (no key window
               needed: the app may not be active). */
            BOOL enabled = [(id)shownIn.windowController validateMenuItem:item];
            LBCheck([NSString stringWithFormat:@"Tasks shown: the menu's %@ not enabled", item.title], shownIn && !enabled, nil);
        }
    }
    for (int i = 0; i < 25; i++) {
        LBClick(LBShown(tasks), @"refresh");
        NSMutableArray *found = [NSMutableArray array];
        for (LBTask *task in tasks.openTasks) {
            if ([task.businessKey isEqualToString:key]) [found addObject:task.name];
        }
        names = found;
        if ([names isEqualToArray:expected]) break;
        LBSpin();
    }
    if (was != tasks) {
        if (was && [workspace.keptScreens containsObject:was]) LBShown(was);
        else if (!was) [workspace showLogbook];
    }
    return names;
}

/* Items chosen in the order's picker, as a user does: its name searched,
   ticked (a picker of several) or its row clicked, Choose. */
static void LBPickItems(LBStockOrderWindowController *editor, NSArray<NSString *> *names) {
    LBPicker *picker = editor.itemPicker;
    LBCheck(@"the item picker, a sheet over the order", picker && editor.window.attachedSheet == picker.panel, editor.lastError);
    BOOL several = ![[picker.table tableColumnWithIdentifier:@"chosen"] isHidden];
    for (NSString *name in names) {
        picker.searchField.stringValue = name;
        [picker search:nil];
        LBPickerRow *found = nil;
        for (LBPickerRow *row in picker.list.arrangedObjects) if ([row.column0 isEqualToString:name]) found = row;
        LBCheck([NSString stringWithFormat:@"%@ found by its name", name], found != nil, [picker.rows valueForKey:@"column0"]);
        if (!found) continue;
        if (several) found.chosen = YES;
        else [picker.list setSelectedObjects:@[ found ]];
        [picker rowTicked:nil];
    }
    LBClick(picker.panel, @"pickerChoose");
    LBCheck(@"the picker gone", !editor.itemPicker && !editor.window.attachedSheet, nil);
}

/* Lines added of the items named, one each. */
static void LBAddLines(LBStockOrderWindowController *editor, NSArray<NSString *> *names) {
    NSUInteger before = editor.lines.count;
    LBClick(editor.window, @"addLine");
    LBPickItems(editor, names);
    LBCheck(@"a line for each item", editor.lines.count == before + names.count, editor.lines);
}

/* The network gone, as far as the app's sync goes: each request it sends
   not answered, as when the Mac is offline. */
@interface LBUnreachable : NSObject <ODataTransport>
@end

@implementation LBUnreachable
- (void)startExchange:(ODataExchange *)exchange {
    exchange.error = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotConnectToHost
                                     userInfo:@{ NSLocalizedDescriptionKey: @"Could not connect to the server." }];
    [exchange finish];
}
@end

/* Offline: a step's form saved here while the server cannot be reached
   waits, kept as after a relaunch, in Go > Tasks in its task's place;
   Start Again forgets it and opens its order for its task, Submit sends it
   once the server is reached again. */
static LBPendingSubmission *LBWaitingRow(LBTasksWindowController *tasks, NSString *expected) {
    LBClick(LBShown(tasks), @"refresh");
    NSInteger row = (NSInteger)tasks.openTasks.count;
    NSTableColumn *taskColumn = [tasks.table tableColumnWithIdentifier:@"task"];
    NSString *listed = tasks.waiting.count == 1 ? [tasks tableView:tasks.table objectValueForTableColumn:taskColumn row:row] : nil;
    LBPendingSubmission *waiting = tasks.waiting.firstObject;
    BOOL taskListed = NO;
    for (LBTask *task in tasks.openTasks) taskListed = taskListed || [task.businessKey isEqualToString:waiting.businessKey];
    LBCheck([NSString stringWithFormat:@"Go > Tasks: %@ waits, saved here, in its task's place", expected],
            [listed isEqualToString:[expected stringByAppendingString:@" — saved here, not submitted"]] && !taskListed,
            listed ?: tasks.messageLabel.stringValue);
    [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    LBSpin();
    return waiting;
}

static void LBWaitingSteps(LBStockWindowController *stock, LBTasksWindowController *tasks) {
    ODataSyncRemote *remote = stock.store.local.engine.remotes.firstObject;
    id<ODataTransport> network = remote.transport;
    LBClick(LBShown(stock), @"newPurchase");
    LBStockOrderWindowController *purchase = LBOpened(stock, [LBStockOrderWindowController class]);
    purchase.quiet = YES;
    NSWindow *window = purchase.window;
    PurchaseOrder *order = (PurchaseOrder *)purchase.order;
    LBAddLines(purchase, @[ @"Bracket" ]);
    /* The chosen line's form in the inspector, the lines' list on the page. */
    LBCheck(@"the order's line form in the inspector", [LBControl(window.contentView, @"lineItem") isDescendantOf:[LBWorkspace current].inspectorPane]
                && ![LBControl(window.contentView, @"linesTable") isDescendantOf:[LBWorkspace current].inspectorPane], nil);
    LBTypeInCell(window, @"linesTable", 1, @"5");
    LBTypeInCell(window, @"linesTable", 2, @"1");
    LBSavedIn(purchase, @"a third purchase, PO-GAR-0003, its line saved");
    NSArray *names = LBTasksOf(tasks, order, @[ @"Confirm the order" ]);
    LBCheck(@"its Confirm the order listed", [names isEqualToArray:@[ @"Confirm the order" ]], names);

    /* Confirmed offline, then started again. */
    remote.transport = [[LBUnreachable alloc] init];
    LBShown(purchase);
    LBClick(window, @"confirmOrder");
    LBClick(purchase.confirmPanel, @"submitConfirm");
    LBCheck(@"offline: confirmed here, the sheet gone, its step saved and waiting", [order.orderState isEqualToString:@"Confirmed"]
                && !window.attachedSheet && !purchase.lastError && [purchase.waiting.formName isEqualToString:@"ConfirmPurchaseOrder"],
            purchase.lastError ?: [NSString stringWithFormat:@"%@; sheet %@; waiting %@; now %@, the last sync %@ (%@); the flow at %@", order.orderState,
                                   window.attachedSheet.title ?: @"none", purchase.waiting.formName ?: @"none", [NSDate date],
                                   stock.store.local.lastSync ?: @"never", stock.store.local.lastSyncError.localizedDescription ?: @"no error",
                                   purchase.flow.step.name]);
    [purchase close];
    LBWaitingRow(tasks, @"Confirm the order");
    NSButton *submit = (NSButton *)LBControl(LBShown(tasks).contentView, @"submitWaiting");
    LBCheck(@"Submit and Start Again for it", submit.isEnabled && ((NSButton *)LBControl(LBShown(tasks).contentView, @"startAgain")).isEnabled, nil);
    LBClick(LBShown(tasks), @"startAgain");
    remote.transport = network;
    LBStockOrderWindowController *again = tasks.orderWindow;
    again.quiet = YES;
    LBCheck(@"Start Again: forgotten, its order opened for its task", tasks.waiting.count == 0
                && stock.store.local.appState.pendingSubmissions.count == 0 && again.isShown
                && [again.title isEqualToString:@"PO-GAR-0003 — Confirm the order"],
            again.title ?: tasks.messageLabel.stringValue);
    window = again.window;
    LBCheck(@"its Confirm the order's sheet at once", window.attachedSheet == again.confirmPanel, again.lastError ?: again.flow.step.formName);
    LBChoose(again.confirmPanel, @"confirmState", @"Confirmed");
    LBClick(again.confirmPanel, @"submitConfirm");
    names = LBTasksOf(tasks, order, @[ @"Receive the goods" ]);
    LBCheck(@"confirmed again, online: submitted, Receive the goods", [names isEqualToArray:@[ @"Receive the goods" ]] && !again.waiting,
            again.lastError ?: names);

    /* Received offline: waiting, kept, and submitted once the server is
       reached. */
    remote.transport = [[LBUnreachable alloc] init];
    LBShown(again);
    LBClick(window, @"receiveGoods");
    LBChoose(again.receivePanel, @"receiveAt", @"Main / Default");
    /* The HIG's dialog keys, as loaded (GNUstep too): Escape dismisses,
       Return does the sheet's action, named for what it does. */
    NSButton *dismiss = (NSButton *)LBControl(again.receivePanel.contentView, @"dismissReceive");
    NSButton *receive = (NSButton *)LBControl(again.receivePanel.contentView, @"submitReceive");
    /* A sheet shown, AppKit makes its Return button the window's default
       button cell (the button then says no key: the window answers Return). */
    BOOL returns = [receive.keyEquivalent isEqualToString:@"\r"] || again.receivePanel.defaultButtonCell == receive.cell;
    LBCheck(@"the Receive sheet: Cancel answers Escape, Receive answers Return", [dismiss.keyEquivalent isEqualToString:@"\e"] && returns
                && [receive.title isEqualToString:@"Receive"],
            [NSString stringWithFormat:@"Cancel's key %@, %@'s key %@", [dismiss.keyEquivalent dataUsingEncoding:NSUTF8StringEncoding],
                                       receive.title, [receive.keyEquivalent dataUsingEncoding:NSUTF8StringEncoding]]);
    LBClick(again.receivePanel, @"submitReceive");
    /* Said in the sync's status, not an alert that only informs (HIG). */
    LBCheck(@"offline: the step waiting said in the sync's status", [again.store.local.status containsString:@"1 step waiting in Tasks."],
            again.store.local.status);
    LBCheck(@"offline: received here, the sheet gone, its step waiting", [order.lbFilled isEqualToString:@"Received"] && !window.attachedSheet
                && [again.waiting.formName isEqualToString:@"ReceiveGoods"],
            again.lastError ?: order.lbFilled);
    [again close];
    NSURL *file = ((NSPersistentStore *)stock.store.local.appState.context.persistentStoreCoordinator.persistentStores.firstObject).URL;
    LBAppState *relaunched = file ? [[LBAppState alloc] initWithStoreURL:file error:NULL] : nil;
    LBPendingSubmission *kept = relaunched.pendingSubmissions.firstObject;
    LBCheck(@"kept as after a relaunch: its form, its order, what it received", relaunched.pendingSubmissions.count == 1
                && [kept.formName isEqualToString:@"ReceiveGoods"] && [kept.businessKey isEqualToString:order.id.UUIDString]
                && [kept.instance containsString:@"<moved>5</moved>"],
            kept.instance ?: file);
    LBWaitingRow(tasks, @"Receive the goods");
    LBClick(LBShown(tasks), @"submitWaiting");
    LBCheck(@"Submit, still offline: not submitted, and said; it still waits", tasks.waiting.count == 1
                && [tasks.messageLabel.stringValue containsString:@"cannot be reached"],
            tasks.messageLabel.stringValue);
    remote.transport = network;
    LBWaitingRow(tasks, @"Receive the goods");
    LBClick(LBShown(tasks), @"submitWaiting");
    LBCheck(@"online again, Submit: submitted, waiting no more", tasks.waiting.count == 0 && [tasks.messageLabel.stringValue hasSuffix:@"submitted."],
            tasks.messageLabel.stringValue);
    names = LBTasksOf(tasks, order, @[]);
    PurchaseOrder *there = LBServerOf(order);
    [there.managedObjectContext refreshObject:there mergeChanges:NO];
    LBCheck(@"its process done with what was saved: no task left, the server's order received and closed",
            names.count == 0 && [there.orderState isEqualToString:@"Closed"], names.count ? names : there.orderState);
}


/* Sales and purchases, each in its window, as a user writes them: a sale
   to Bob of three bolts, numbered, confirmed with ConfirmSaleOrder,
   shipped in two from Shelf A with ShipGoods, its process (order to cash)
   asking each step in Go > Tasks and closing it;
   a purchase from Parts Ltd of ten brackets at a cost of 1, confirmed,
   received in two at Default, a damaged one sent back. Each the server's.
   The purchase's process (Server/LBWorkflow.h) in Go > Tasks:
   Confirm the order, then Receive the goods, then nothing, each step done
   in the order's window with its form (ConfirmPurchaseOrder,
   ReceiveGoods), saved and submitted to its task. Another
   purchase's Confirm the order opened from there, in the order's window
   titled with it, cancelled: its task gone. */
static void LBStockOrderSteps(LBStockWindowController *stock, StockItem *bolt, StockItem *bracket) {
    [stock.tabs selectTabViewItemWithIdentifier:@"saleOrders"];
    LBSpin();
    LBClick(LBShown(stock), @"newSale");
    LBStockOrderWindowController *sale = LBOpened(stock, [LBStockOrderWindowController class]);
    sale.quiet = YES;
    NSWindow *window = sale.window;
    SaleOrder *order = (SaleOrder *)sale.order;
    LBCheck(@"a new sale, SO-GAR-0001, to Bob, in its window", [order.lb_number isEqualToString:@"SO-GAR-0001"]
                && [order.customer.lbTitle isEqualToString:@"Bob's Garage"],
            order.lb_number);
    LBCheck(@"shipped to his yard", [order.shipTo.addressLines isEqualToString:@"1 Yard Lane"], order.shipTo);
    LBAddLines(sale, @[ @"Bolt" ]);
    LBTypeInCell(window, @"linesTable", 1, @"3");
    SaleLine *line = sale.lineList.selectedObjects.firstObject;
    LBCheck(@"its line: 3 bolts at their price", [line.stockItem.objectID isEqual:bolt.objectID] && LBIs(line.quantity, @"3")
                                                   && LBIs(line.linePriceAmount, @"0.5"),
            line.quantity);
    LBSavedIn(sale, @"the sale saved");
    LBCheck(@"its window the model's EditSaleOrder, Model/Selling.flow at the order",
            [sale.orderForm.session.form.name isEqualToString:@"EditSaleOrder"] && [sale.flow.step.formName isEqualToString:@"EditSaleOrder"],
            sale.orderForm.session.form.name ?: sale.flow.step.formName);
    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = LBTasksOf(tasks, order, @[ @"Confirm the order" ]);
    LBCheck(@"order to cash started: its Confirm the order", [names isEqualToArray:@[ @"Confirm the order" ]], tasks.messageLabel.stringValue ?: names);
    LBShown(sale);
    LBClick(window, @"confirmOrder");
    LBCheck(@"Confirm: its sheet, ConfirmSaleOrder over the order, Confirmed chosen", window.attachedSheet == sale.confirmPanel
                && [sale.flow.step.formName isEqualToString:@"ConfirmSaleOrder"] && [[sale.confirmForm valueForKey:@"orderState"] isEqualToString:@"Confirmed"],
            sale.lastError ?: sale.flow.step.formName);
    LBClick(sale.confirmPanel, @"submitConfirm");
    LBCheck(@"confirmed", [order.orderState isEqualToString:@"Confirmed"] && !sale.lastError && !window.attachedSheet, sale.lastError ?: order.orderState);
    names = LBTasksOf(tasks, order, @[ @"Ship the goods" ]);
    LBCheck(@"its task done with its form, submitted: Ship the goods", [names isEqualToArray:@[ @"Ship the goods" ]], names);
    LBShown(sale);
    LBChoose(window, @"moveAt", @"Garage / Shelf A");
    [sale.lineList setSelectedObjects:@[ line ]];
    LBTypeStaying(window, @"moveQuantity", @"2");
    LBClick(window, @"moveLine");
    NSSet *shipping = [sale.shipForm valueForKey:@"moves"];
    LBCheck(@"Ship: its sheet, ShipGoods, a move of 2 of the line from Shelf A", window.attachedSheet == sale.shipPanel && shipping.count == 1
                && LBIs([shipping.anyObject valueForKey:@"moved"], @"2") && [[[sale.shipForm valueForKey:@"shippedFrom"] lbTitle] isEqualToString:@"Garage / Shelf A"],
            sale.lastError ?: shipping);
    LBClick(sale.shipPanel, @"submitShip");
    LBCheck(@"2 shipped from Shelf A: partly shipped", LBIs(line.shippedQuantity, @"2") && [order.lbFilled isEqualToString:@"Partly"] && !window.attachedSheet,
            sale.lastError ?: [NSString stringWithFormat:@"shipped %@, %@", line.shippedQuantity, order.lbFilled]);
    Move *shipped = [[line.moves allObjects] firstObject];
    LBCheck(@"its move worked out as it saved: the line's bolt, from Shelf A, by who shipped it", [shipped.stockItem.objectID isEqual:bolt.objectID]
                && [shipped.source.lbTitle isEqualToString:@"Garage / Shelf A"] && shipped.user && shipped.moment,
            shipped.source.lbTitle ?: shipped);
    names = LBTasksOf(tasks, order, @[ @"Ship the goods" ]);
    LBCheck(@"partly shipped: Ship the goods again", [names isEqualToArray:@[ @"Ship the goods" ]], names);
    LBShown(sale);
    LBClick(window, @"moveOutstanding");
    LBClick(sale.shipPanel, @"submitShip");
    LBCheck(@"the rest shipped: fully, in two shipments", [order.lbFilled isEqualToString:@"Shipped"] && sale.documents.count == 2,
            sale.lastError ?: order.lbFilled);
    names = LBTasksOf(tasks, order, @[]);
    SaleOrder *sold = LBServerOf(order);
    [sold.managedObjectContext refreshObject:sold mergeChanges:NO];
    LBCheck(@"its process done: no task left, the server's order closed", names.count == 0 && [sold.orderState isEqualToString:@"Closed"],
            names.count ? names : sold.orderState);
    NSArray *noOnes = LBServerObjects([Customer class], [NSPredicate predicateWithFormat:@"contact == nil"]);
    LBCheck(@"every customer a contact's: none of no one made by the sale's saves", noOnes.count == 0, @(noOnes.count));
    [sale close];

    NSDecimalNumber *bracketsBefore = [LBServerOf(bracket) totalQuantity];
    [stock.tabs selectTabViewItemWithIdentifier:@"purchaseOrders"];
    LBSpin();
    LBClick(LBShown(stock), @"newPurchase");
    LBStockOrderWindowController *purchase = LBOpened(stock, [LBStockOrderWindowController class]);
    purchase.quiet = YES;
    window = purchase.window;
    PurchaseOrder *bought = (PurchaseOrder *)purchase.order;
    LBCheck(@"a new purchase, PO-GAR-0001, from Parts Ltd", [bought.lb_number isEqualToString:@"PO-GAR-0001"]
                && [bought.supplier.lbTitle isEqualToString:@"Parts Ltd"],
            bought.lb_number);
    /* Added wrong, a bolt; another item chosen for the line by its …. */
    LBAddLines(purchase, @[ @"Bolt" ]);
    LBClick(window, @"chooseLineItem");
    LBPickItems(purchase, @[ @"Bracket" ]);
    LBCheck(@"the line's item changed", purchase.lines.count == 1 && [[[purchase.lines.firstObject stockItem] itemName] isEqualToString:@"Bracket"],
            purchase.lines);
    LBTypeInCell(window, @"linesTable", 1, @"10");
    /* Of an item with no unit cost (a new one): saving says which value
       of what is missing, not Core Data's "Please provide a valid value". */
    PurchaseLine *uncosted = purchase.lines.lastObject;
    uncosted.lineUnitCostAmount = nil;
    uncosted.lineUnitCostCurrency = nil;
    LBMenuCommand(window, @selector(save:));
    NSString *refusal = purchase.lastError.localizedRecoverySuggestion ?: purchase.lastError.localizedDescription;
    LBCheck(@"saved with no unit cost: refused, saying the purchase line's unit cost is missing",
            [refusal containsString:@"Purchase line of Bracket: its line unit cost amount is missing."],
            refusal);
    LBTypeInCell(window, @"linesTable", 2, @"1");
    LBSavedIn(purchase, @"its line, 10 brackets at 1, saved");
    /* Received before it is confirmed: refused, and nothing of it made. */
    LBClick(window, @"receiveGoods");
    LBCheck(@"Receive of a draft: refused, no sheet, no receipt; still a draft",
            !window.attachedSheet && purchase.lastError && purchase.documents.count == 0 && [bought.orderState isEqualToString:@"Draft"],
            purchase.lastError.localizedDescription ?: @"not refused");
    if (window.attachedSheet) [purchase dismissForm:nil];
    names = LBTasksOf(tasks, bought, @[ @"Confirm the order" ]);
    LBCheck(@"Go > Tasks: its Confirm the order", [names isEqualToArray:@[ @"Confirm the order" ]], tasks.messageLabel.stringValue ?: names);
    LBShown(purchase);
    LBCheck(@"its window the model's EditPurchaseOrder", [purchase.orderForm.session.form.name isEqualToString:@"EditPurchaseOrder"],
            purchase.orderForm);
    LBCheck(@"Model/Purchasing.flow: at the order, EditPurchaseOrder", [purchase.flow.step.formName isEqualToString:@"EditPurchaseOrder"]
                && purchase.flow.steps.count == 1,
            purchase.flow.step.formName ?: @"no flow");
    LBClick(window, @"confirmOrder");
    LBCheck(@"Confirm: its sheet, ConfirmPurchaseOrder, Confirmed chosen, its line listed",
            window.attachedSheet == purchase.confirmPanel && [[purchase.confirmForm valueForKey:@"orderState"] isEqualToString:@"Confirmed"]
                && [[purchase.confirmForm valueForKey:@"purchaseLines"] count] == 1,
            purchase.lastError ?: [purchase.confirmForm valueForKey:@"orderState"]);
    LBCheck(@"the flow's Confirm trigger: ConfirmPurchaseOrder over the order, on it",
            [purchase.flow.step.formName isEqualToString:@"ConfirmPurchaseOrder"] && purchase.flow.step.overlay
                && [purchase.flow.step.key isEqualToString:bought.id.UUIDString] && purchase.flow.steps.count == 2,
            purchase.flow.step.formName);
    LBClick(purchase.confirmPanel, @"submitConfirm");
    LBCheck(@"confirmed", [bought.orderState isEqualToString:@"Confirmed"] && !purchase.lastError && !window.attachedSheet,
            purchase.lastError ?: bought.orderState);
    LBCheck(@"its SubmitDone: closed back to the order", [purchase.flow.step.formName isEqualToString:@"EditPurchaseOrder"]
                && purchase.flow.steps.count == 1,
            purchase.flow.step.formName);
    names = LBTasksOf(tasks, bought, @[ @"Receive the goods" ]);
    LBCheck(@"its task done with its form, submitted: Receive the goods", [names isEqualToArray:@[ @"Receive the goods" ]], names);
    LBClick(window, @"receiveGoods");
    NSSet *received = [purchase.receiveForm valueForKey:@"moves"];
    LBCheck(@"Receive: its sheet, ReceiveGoods, a move of the 10 outstanding", window.attachedSheet == purchase.receivePanel && received.count == 1
                && LBIs([received.anyObject valueForKey:@"moved"], @"10"),
            purchase.lastError ?: received);
    LBCheck(@"the flow's Receive trigger: ReceiveGoods over the order, given it",
            [purchase.flow.step.formName isEqualToString:@"ReceiveGoods"] && purchase.flow.step.overlay
                && [purchase.flow.step.given[@"purchaseOrder"] isEqualToString:bought.id.UUIDString],
            purchase.flow.step.given);
    LBChoose(purchase.receivePanel, @"receiveAt", @"Main / Default");
    NSTableView *moves = (NSTableView *)LBControl(purchase.receivePanel.contentView, @"receiveMovesTable");
    [moves selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBTypeInCell(purchase.receivePanel, @"receiveMovesTable", 2, @"4");
    LBClick(purchase.receivePanel, @"submitReceive");
    LBCheck(@"4 received: partly", [bought.lbFilled isEqualToString:@"Partly"] && !window.attachedSheet, purchase.lastError ?: bought.lbFilled);
    names = LBTasksOf(tasks, bought, @[ @"Receive the goods" ]);
    LBClick(window, @"receiveGoods");
    LBCheck(@"Receive again: the 6 outstanding", LBIs([[[purchase.receiveForm valueForKey:@"moves"] anyObject] valueForKey:@"moved"], @"6"),
            purchase.lastError ?: [purchase.receiveForm valueForKey:@"moves"]);
    LBChoose(purchase.receivePanel, @"receiveAt", @"Main / Default");
    LBClick(purchase.receivePanel, @"submitReceive");
    NSDecimalNumber *brackets = [LBServerOf(bracket) totalQuantity];
    LBCheck(@"the rest received: fully, in two receipts; 10 brackets more on hand",
            [bought.lbFilled isEqualToString:@"Received"] && purchase.documents.count == 2
                && [brackets compare:[bracketsBefore decimalNumberByAdding:LBN10()]] == NSOrderedSame,
            purchase.lastError ?: brackets);
    /* A receipt chosen, as a user clicks it: the inspector shows it, its
       number and what it moved; the line chosen again, its form back. */
    {
        LBShown(purchase);
        NSTableView *receipts = (NSTableView *)LBControl(window.contentView, @"documentsTable");
        NSTableView *lines = (NSTableView *)LBControl(window.contentView, @"linesTable");
        NSInteger line = lines.selectedRow;
        [window makeFirstResponder:receipts];
        [receipts selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
        LBSpin();
        NSTabView *pages = [LBWorkspace current].windowController.inspectorPages;
        NSTextField *number = (NSTextField *)LBControl([LBWorkspace current].inspectorPane, @"row-documentsTable-0");
        NSTableView *moved = (NSTableView *)LBControl([LBWorkspace current].inspectorPane, @"row-documentsTable-moves");
        LBCheck(@"a receipt chosen: the inspector shows it, its number and what it moved",
                [pages.selectedTabViewItem.identifier isEqual:@"screen"] && [purchase.inspectorPages.selectedTabViewItem.identifier isEqual:@"row-documentsTable"]
                    && number.stringValue.length > 0 && moved.numberOfRows > 0,
                [NSString stringWithFormat:@"page %@, number '%@', %ld moves", purchase.inspectorPages.selectedTabViewItem.identifier, number.stringValue,
                                           (long)moved.numberOfRows]);
        [window makeFirstResponder:lines];
        [lines selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)MAX(line, 0)] byExtendingSelection:NO];
        /* Clicked, as a user does (the row chosen already: no change of
           selection, the click shows it). */
        [lines sendAction:lines.action to:lines.target];
        LBSpin();
        LBCheck(@"the line chosen again: its form in the inspector", [purchase.inspectorPages.selectedTabViewItem.identifier isEqual:@"row-linesTable"],
                purchase.inspectorPages.selectedTabViewItem.identifier);
    }
    names = LBTasksOf(tasks, bought, @[]);
    LBCheck(@"its process done: no task of its left", names.count == 0, names);
    PurchaseOrder *kept = LBServerOf(bought);
    [kept.managedObjectContext refreshObject:kept mergeChanges:NO];
    LBCheck(@"and the order closed by it", [kept.orderState isEqualToString:@"Closed"], kept.orderState);
    LBChoose(window, @"returnReason", @"Damaged");
    LBChoose(window, @"moveAt", @"Main / Default");
    [purchase.lineList setSelectedObjects:@[ purchase.lines.firstObject ]];
    LBTypeStaying(window, @"moveQuantity", @"1");
    LBClick(window, @"returnLine");
    LBCheck(@"Return Line: its sheet, RequestSupplierReturn, a damaged bracket", window.attachedSheet == purchase.returnAskPanel
                && [purchase.returnAskForm.session.form.name isEqualToString:@"RequestSupplierReturn"]
                && [[purchase.returnAskForm valueForKey:@"returnReason"] isEqualToString:@"Damaged"],
            purchase.lastError ?: purchase.returnAskForm);
    LBClick(purchase.returnAskPanel, @"submitReturnAsk");
    SupplierReturn *sent = purchase.returns.firstObject;
    NSDecimalNumber *left = [LBServerOf(bracket) totalQuantity];
    LBCheck(@"asked for: PO-GAR-0001/1, listed, requested; nothing sent back yet", purchase.returns.count == 1
                && [sent.lbNumber isEqualToString:@"PO-GAR-0001/1"] && [sent.returnState isEqualToString:@"Requested"]
                && [left compare:brackets] == NSOrderedSame && !window.attachedSheet,
            purchase.lastError ?: left);
    names = LBTasksOf(tasks, sent, @[ @"Send the return" ]);
    LBCheck(@"supplier return started: Send the return", [names isEqualToArray:@[ @"Send the return" ]], names);
    NSUInteger sending = NSNotFound;
    for (NSUInteger i = 0; i < tasks.openTasks.count && sending == NSNotFound; i++) {
        if ([tasks.openTasks[i].businessKey isEqualToString:sent.id.UUIDString]) sending = i;
    }
    if (sending != NSNotFound) {
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:sending] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        LBStockOrderWindowController *sender = tasks.orderWindow;
        sender.quiet = YES;
        LBCheck(@"opened in the order's window, SendSupplierReturn's sheet at once", sender.window.attachedSheet == sender.returnDoPanel
                    && [sender.returnDoForm.session.form.name isEqualToString:@"SendSupplierReturn"],
                sender.lastError ?: sender.returnDoForm);
        LBChoose(sender.returnDoPanel, @"returnDoAt", @"Main / Default");
        LBChoose(sender.returnDoPanel, @"returnDoState", @"Returned");
        LBClick(sender.returnDoPanel, @"submitReturnDone");
        left = [LBServerOf(bracket) totalQuantity];
        SupplierReturn *there = LBServerOf(sent);
        [there.managedObjectContext refreshObject:there mergeChanges:NO];
        LBCheck(@"a damaged bracket sent back from Main / Default: returned, 9 more on hand than before",
                [there.returnState isEqualToString:@"Returned"] && there.moves.count == 1
                    && [left compare:[brackets decimalNumberBySubtracting:[NSDecimalNumber one]]] == NSOrderedSame && !sender.window.attachedSheet,
                sender.lastError ?: left);
        names = LBTasksOf(tasks, sent, @[]);
        LBCheck(@"and its task done", names.count == 0, names);
        [sender close];
    }
    LBShown(purchase);
    LBSnapshot(window, @"stock-purchase");
    [purchase close];

    LBClick(LBShown(stock), @"newPurchase");
    LBStockOrderWindowController *another = LBOpened(stock, [LBStockOrderWindowController class]);
    another.quiet = YES;
    PurchaseOrder *second = (PurchaseOrder *)another.order;
    LBSavedIn(another, @"another purchase, PO-GAR-0002, saved a draft");
    [another close];
    names = LBTasksOf(tasks, second, @[ @"Confirm the order" ]);
    NSUInteger row = NSNotFound;
    for (NSUInteger i = 0; i < tasks.openTasks.count && row == NSNotFound; i++) {
        if ([tasks.openTasks[i].businessKey isEqualToString:second.id.UUIDString]) row = i;
    }
    LBCheck(@"its Confirm the order listed", row != NSNotFound, names);
    if (row != NSNotFound) {
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        LBStockOrderWindowController *step = tasks.orderWindow;
        step.quiet = YES;
        LBCheck(@"opened in the order's window, titled with the task", step.isShown
                    && [step.title isEqualToString:@"PO-GAR-0002 — Confirm the order"],
                step.title);
        LBSnapshot(tasks.window, @"tasks");
        LBCheck(@"its step's sheet at once: the flow's Confirm entry, on the order", step.window.attachedSheet == step.confirmPanel
                    && [step.flow.step.formName isEqualToString:@"ConfirmPurchaseOrder"] && step.flow.steps.count == 1
                    && [step.flow.step.key isEqualToString:second.id.UUIDString],
                step.lastError ?: step.flow.step.formName);
        LBChoose(step.confirmPanel, @"confirmState", @"Cancelled");
        LBClick(step.confirmPanel, @"submitConfirm");
        LBCheck(@"cancelled there: the title says the task no more; the flow at the order again",
                [[step.order valueForKey:@"orderState"] isEqualToString:@"Cancelled"] && [step.title isEqualToString:@"PO-GAR-0002"]
                    && [step.flow.step.formName isEqualToString:@"EditPurchaseOrder"] && !step.window.attachedSheet,
                step.lastError ?: step.title);
        names = LBTasksOf(tasks, second, @[]);
        LBCheck(@"and its task gone from the list", names.count == 0, names);
        [step close];
    }
    LBWaitingSteps(stock, tasks);
    [tasks close];
    [stock.tabs selectTabViewItemWithIdentifier:@"saleOrders"];
    LBSpin();
    LBCheck(@"the stock window told: its sale shipped", [[stock.saleOrders.firstObject lbFilled] isEqualToString:@"Shipped"],
            [stock.saleOrders valueForKey:@"lbFilled"]);
}

/* Looking back, as a user does: the changelog, filtered by item and by
   what made the moves, before and after; a count of Shelf A, in its
   window, a bolt found of two and four brackets not expected, posted; the
   overview, what it holds weighs and takes up, its rule due ordered. */
static void LBStockLookingBackSteps(LBStockWindowController *stock, StockItem *bolt, StockItem *bracket) {
    NSWindow *window = LBShown(stock);
    [stock.tabs selectTabViewItemWithIdentifier:@"changes"];
    LBSpin();
    NSUInteger all = [stock.changeList.arrangedObjects count];
    NSSet *catalogs = [NSSet setWithArray:[stock.catalogMoves valueForKeyPath:@"stockItem.catalog"]];
    LBCheck(@"the changelog: every move of the catalog's, and only those", all > 0 && all == stock.catalogMoves.count
                                                                            && [catalogs isEqualToSet:[NSSet setWithObject:stock.catalog]],
            @(all));
    LBChoose(window, @"changeItem", @"Bolt");
    NSArray *shown = stock.changeList.arrangedObjects;
    LBCheck(@"filtered by Bolt: its moves alone", shown.count > 0 && shown.count < all
                                                      && [[NSSet setWithArray:[shown valueForKeyPath:@"move.stockItem.itemName"]] isEqualToSet:
                                                             [NSSet setWithObject:@"Bolt"]],
            @(shown.count));
    LBChoose(window, @"changeKind", @"Shipment");
    shown = stock.changeList.arrangedObjects;
    LBCheck(@"and by Shipment: the sale's two", shown.count == 2 && [[NSSet setWithArray:[shown valueForKeyPath:@"move.lbKind"]] isEqualToSet:
                                                                         [NSSet setWithObject:@"Shipment"]],
            [shown valueForKeyPath:@"move.lbWhat"]);
    /* Open: what made the shipment, its sale, shown in the main pane;
       Back to the changelog. */
    [stock.changeList setSelectionIndex:0];
    LBClick(window, @"openChange");
    LBScreen *opened = [LBWorkspace current].shownScreen;
    NSManagedObject *shippedFor = ((LBChange *)shown.firstObject).move.shipment.saleOrder;
    LBCheck(@"Open: the shipment's sale, in its screen", [opened isKindOfClass:[LBStockOrderWindowController class]] && shippedFor
                && [((LBStockOrderWindowController *)opened).order.objectID isEqual:shippedFor.objectID],
            opened.title);
    [[LBWorkspace current] goBack:nil];
    LBSpin();
    LBCheck(@"Back: the changelog again", stock.isShown && [stock.tabs.selectedTabViewItem.identifier isEqual:@"changes"],
            [LBWorkspace current].shownScreen.title);
    if (opened != stock) [opened close];
    LBChoose(window, @"changeKind", @"Transfer");
    LBChange *transfer = [stock.changeList.arrangedObjects firstObject];
    LBCheck(@"the transfer, before and after at each end", [transfer.fromTitle isEqualToString:@"Main / Default: 20 → 15"]
                                                             && [transfer.toTitle isEqualToString:@"Garage / Shelf A: 0 → 5"],
            [NSString stringWithFormat:@"%@ | %@", transfer.fromTitle, transfer.toTitle]);
    LBChoose(window, @"changeItem", @"All items");
    LBChoose(window, @"changeKind", @"All");
    LBCheck(@"the filters cleared: all again", [stock.changeList.arrangedObjects count] == all, @([stock.changeList.arrangedObjects count]));
    LBSnapshot(window, @"stock-changelog");

    [stock.tabs selectTabViewItemWithIdentifier:@"counts"];
    LBSpin();
    LBClick(LBShown(stock), @"newCount");
    LBStockCountWindowController *counting = LBOpened(stock, [LBStockCountWindowController class]);
    counting.quiet = YES;
    NSWindow *sheet = counting.window;
    LBChoose(sheet, @"countPlace", @"Garage / Shelf A");
    LBClick(sheet, @"startCount");
    CountLine *boltRow = [counting.countRows.arrangedObjects firstObject];
    LBCheck(@"a count of Shelf A started, a view of CountStock: the bolts held there",
            [counting.countForm.session.form.name isEqualToString:@"CountStock"] && [counting.countRows.arrangedObjects count] == 1
                && [boltRow.stockItem.itemName isEqualToString:@"Bolt"],
            [counting.countRows.arrangedObjects valueForKeyPath:@"stockItem.itemName"]);
    LBClick(sheet, @"countShowsExpected");
    LBCheck(@"what is held shown when asked: 2", LBIs(boltRow.held, @"2")
                && ![[counting.countRowsTable tableColumnWithIdentifier:@"expected"] isHidden],
            boltRow.held);
    [counting.countRows setSelectedObjects:boltRow ? @[ boltRow ] : @[]];
    LBTypeInCell(sheet, @"countRowsTable", 3, @"1");
    LBClick(sheet, @"addCountRow");
    LBChoose(sheet, @"countRowItem", @"Bracket");
    LBTypeInCell(sheet, @"countRowsTable", 3, @"4");
    LBSnapshot(sheet, @"stock-count");
    LBClick(sheet, @"submitCount");
    StockCount *count = counting.submitted;
    NSPredicate *atShelfA = [NSPredicate predicateWithFormat:@"location.id == %@", boltRow.location.id];
    NSMutableDictionary *held = [NSMutableDictionary dictionary];
    for (Holding *holding in LBServerObjects([Holding class], atShelfA)) held[holding.stockItem.itemName ?: @""] = holding.quantity;
    LBCheck(@"submitted: CT-GAR-0001, counted, its two lines, nothing adjusted yet: the server holds 2 bolts at Shelf A",
            [count.lbNumber isEqualToString:@"CT-GAR-0001"] && [count.countState isEqualToString:@"Counted"] && count.countLines.count == 2
                && count.moves.count == 0 && LBIs(held[@"Bolt"], @"2") && !held[@"Bracket"],
            counting.lastError ?: held);
    [counting close];
    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = LBTasksOf(tasks, count, @[ @"Review the count" ]);
    LBCheck(@"count review started: Review the count, a manager's", [names isEqualToArray:@[ @"Review the count" ]], tasks.messageLabel.stringValue ?: names);
    NSUInteger row = NSNotFound;
    for (NSUInteger i = 0; i < tasks.openTasks.count && row == NSNotFound; i++) {
        if ([tasks.openTasks[i].businessKey isEqualToString:count.id.UUIDString]) row = i;
    }
    if (row != NSNotFound) {
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        LBStockCountWindowController *review = (LBStockCountWindowController *)tasks.stepWindow;
        review.quiet = YES;
        LBCheck(@"opened in the count's window, its review's sheet at once: ReviewStockCount, its two lines",
                [review isKindOfClass:[LBStockCountWindowController class]] && review.window.attachedSheet == review.reviewPanel
                    && [review.reviewForm.session.form.name isEqualToString:@"ReviewStockCount"] && [[review.reviewForm valueForKey:@"countLines"] count] == 2,
                review.lastError ?: review.reviewForm);
        LBChoose(review.reviewPanel, @"reviewState", @"Posted");
        LBClick(review.reviewPanel, @"submitReview");
        [held removeAllObjects];
        for (Holding *holding in LBServerObjects([Holding class], atShelfA)) held[holding.stockItem.itemName ?: @""] = holding.quantity;
        StockCount *there = LBServerOf(count);
        [there.managedObjectContext refreshObject:there mergeChanges:NO];
        LBCheck(@"posted: its two adjustments; the server holds 1 bolt and 4 brackets at Shelf A",
                [there.countState isEqualToString:@"Posted"] && there.moves.count == 2 && LBIs(held[@"Bolt"], @"1") && LBIs(held[@"Bracket"], @"4")
                    && !review.window.attachedSheet,
                review.lastError ?: held);
        names = LBTasksOf(tasks, count, @[]);
        LBCheck(@"and its task done", names.count == 0, names);
        [review close];
    }

    /* Counted again, as held (1 bolt, 4 brackets): nothing to adjust,
       submitted and posted all the same. */
    [stock.tabs selectTabViewItemWithIdentifier:@"counts"];
    LBSpin();
    LBClick(LBShown(stock), @"newCount");
    LBStockCountWindowController *recount = LBOpened(stock, [LBStockCountWindowController class]);
    recount.quiet = YES;
    sheet = recount.window;
    LBChoose(sheet, @"countPlace", @"Garage (all of it)");
    LBClick(sheet, @"startCount");
    for (CountLine *line in [recount.countRows.arrangedObjects copy]) {
        [recount.countRows setSelectedObjects:@[ line ]];
        LBTypeInCell(sheet, @"countRowsTable", 3, line.held.stringValue ?: @"0");
    }
    LBClick(sheet, @"submitCount");
    StockCount *asHeld = recount.submitted;
    LBCheck(@"counted as held: CT-GAR-0002 submitted, counted", [asHeld.lbNumber isEqualToString:@"CT-GAR-0002"]
                && [asHeld.countState isEqualToString:@"Counted"],
            recount.lastError.localizedRecoverySuggestion ?: recount.lastError ?: asHeld.countState);
    [recount close];
    names = asHeld ? LBTasksOf(tasks, asHeld, @[ @"Review the count" ]) : @[];
    row = NSNotFound;
    for (NSUInteger i = 0; i < tasks.openTasks.count && row == NSNotFound; i++) {
        if ([tasks.openTasks[i].businessKey isEqualToString:asHeld.id.UUIDString]) row = i;
    }
    LBCheck(@"its Review the count", row != NSNotFound, names);
    if (row != NSNotFound) {
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        LBStockCountWindowController *review = (LBStockCountWindowController *)tasks.stepWindow;
        review.quiet = YES;
        LBChoose(review.reviewPanel, @"reviewState", @"Posted");
        LBClick(review.reviewPanel, @"submitReview");
        StockCount *there = LBServerOf(asHeld);
        [there.managedObjectContext refreshObject:there mergeChanges:NO];
        LBCheck(@"posted, nothing adjusted", [there.countState isEqualToString:@"Posted"] && there.moves.count == 0 && !review.window.attachedSheet,
                review.lastError.localizedRecoverySuggestion ?: review.lastError ?: there.countState);
        [review close];
    }
    [tasks close];

    LBSpin();
    LBCheck(@"the Counts tab lists it", [[stock.catalogCounts valueForKey:@"lbNumber"] containsObject:@"CT-GAR-0001"],
            [stock.catalogCounts valueForKey:@"lbNumber"]);

    [stock.tabs selectTabViewItemWithIdentifier:@"overview"];
    LBSpin();
    LBCheck(@"the overview: 3 items, its categories, locations, a supplier and a customer",
            stock.overviewItems.integerValue == 3 && stock.overviewCategories.integerValue == 1 && stock.overviewLocations.integerValue == 3
                && stock.overviewSuppliers.integerValue == 1 && stock.overviewCustomers.integerValue == 1,
            [NSString stringWithFormat:@"%@ %@ %@", stock.overviewItems, stock.overviewLocations, stock.overviewSuppliers]);
    LBCheck(@"the bolts' rule due, no order open: the sale and the purchase closed by their processes, all shipped and received",
            stock.rulesDue.count == 1 && [[stock.rulesDue.firstObject stockItem].itemName isEqualToString:@"Bolt"]
                && [stock.ordersOpen count] == 0,
            [stock.ordersOpen valueForKey:@"lb_number"]);
    NSDecimalNumber *bolts = [LBServerOf(bolt) totalQuantity];
    LBCheck(@"what it holds weighs and takes up: the bolts', 10 g and 5 cm3 each, in kg and cm",
            [stock.overviewTotals.weight compare:[bolts decimalNumberByMultiplyingBy:[NSDecimalNumber decimalNumberWithString:@"0.01"]]] == NSOrderedSame
                && [stock.overviewTotals.volume compare:[bolts decimalNumberByMultiplyingBy:[NSDecimalNumber decimalNumberWithString:@"5"]]] == NSOrderedSame
                && [stock.overviewVolume hasSuffix:@" cm³"],
            [NSString stringWithFormat:@"%@ bolts: %@, %@", bolts, stock.overviewWeight, stock.overviewVolume]);
    LBSnapshot(window, @"stock-overview");
    LBClick(window, @"reorder");
    PurchaseOrder *draft = stock.purchaseList.selectedObjects.firstObject;
    PurchaseLine *wanted = draft.purchaseLines.anyObject;
    LBCheck(@"ordered: a draft from Parts Ltd for bolts, in packs of 50, at least 100, chosen in Purchases",
            [draft.orderState isEqualToString:@"Draft"] && [draft.supplier.lbTitle isEqualToString:@"Parts Ltd"]
                && [wanted.stockItem.itemName isEqualToString:@"Bolt"] && wanted.quantity.integerValue >= 100
                && wanted.quantity.integerValue % 50 == 0 && [stock.tabs.selectedTabViewItem.identifier isEqual:@"purchaseOrders"],
            stock.lastError ?: [NSString stringWithFormat:@"%@ %@ %@; purchases listed %lu, chosen %@, tab %@", draft.lb_number,
                                                          wanted.stockItem.itemName, wanted.quantity,
                                                          (unsigned long)[stock.purchaseList.arrangedObjects count],
                                                          stock.purchaseList.selectionIndexes, stock.tabs.selectedTabViewItem.identifier]);
}

/* The stock windows (docs/STOCK.md): a catalog made, its settings in their
   window; items each in a window of its own, priced, moved, a kit
   assembled; orders, a count, the lists. Each saved, the server's, and the
   windows told of each other's changes. */
static void LBPartsSteps(LBMainWindowController *controller, LBStockWindowController *stock, StockItem *bolt);
static void LBReservedPartsSteps(LBMainWindowController *controller, StockItem *bolt);

static void LBStockSteps(LBMainWindowController *controller) {
    [NSApp sendAction:@selector(showStock:) to:nil from:nil];
    LBSpin();
    NSWindow *window = LBStockWindow();
    LBStockWindowController *stock = [LBWorkspace current].stock;
    LBCheck(@"the stock's screen", window != nil, nil);
    if (!window) return;
    stock.quiet = YES;
    /* With no catalog, what needs one cannot be clicked; with one, can. */
    NSMutableArray *ofCatalog = [NSMutableArray array];
    for (NSString *name in @[ @"addItem", @"newSale", @"newPurchase", @"newCount" ]) {
        /* On a tab not shown too: each tab's view. */
        NSButton *button = (NSButton *)LBControl(window.contentView, name);
        for (NSTabViewItem *tab in stock.tabs.tabViewItems) button = button ?: (NSButton *)LBControl(tab.view, name);
        if (button) [ofCatalog addObject:button];
    }
    LBCheck(@"Add, New Sale, New Purchase, New Count there", ofCatalog.count == 4, [ofCatalog valueForKey:@"identifier"]);
    NSMutableArray *enabled = [NSMutableArray array];
    for (NSButton *button in ofCatalog) {
        if (button.isEnabled) [enabled addObject:button.identifier];
    }
    LBCheck(@"no catalog yet: they are not enabled", stock.catalog || !enabled.count, enabled);
    /* The sidebar's +: New Catalog. */
    [NSApp sendAction:@selector(newCatalog:) to:[LBWorkspace current] from:nil];
    LBSpin();
    [enabled removeAllObjects];
    for (NSButton *button in ofCatalog) {
        if (!button.isEnabled) [enabled addObject:button.identifier];
    }
    LBCheck(@"a catalog: they are enabled", stock.catalog && !enabled.count, enabled);
    Catalog *kept = LBServerOf(stock.catalog);
    LBCheck(@"a new catalog, saved: the user's, with its warehouse Main and its Default location",
            [kept.catalogOwner.email isEqualToString:stock.store.user.email] && [[[kept.warehouses anyObject] warehouseName] isEqualToString:@"Main"]
                && [[[[[kept.warehouses anyObject] locations] anyObject] locationName] isEqualToString:@"Default"],
            stock.lastError ?: kept);
    LBCatalogSettingsWindowController *settings = LBOpened(stock, [LBCatalogSettingsWindowController class]);
    if (!settings) return;
    LBStockSettingsSteps(stock, settings);

    LBStockItemWindowController *card = LBAddStockItem(stock, @"Bolt");
    StockItem *bolt = card.item;
    NSWindow *boltWindow = card.window;
    /* The item's tabs' row forms in the inspector, each tab's page; a tab
       with none (Units): No Selection. */
    {
        LBWorkspace *workspace = [LBWorkspace current];
        NSTabView *pages = workspace.windowController.inspectorPages;
        NSArray *forms = @[ @[ @"stock", @"stockQuantity" ], @[ @"recipe", @"kitComponent" ], @[ @"suppliers", @"supplierItemSupplier" ],
                            @[ @"codes", @"itemCodeKind" ], @[ @"reorder", @"reorderWarehouse" ] ];
        for (NSArray *form in forms) {
            [card.cardTabs selectTabViewItemWithIdentifier:form[0]];
            LBSpin();
            NSView *control = LBControl(boltWindow.contentView, form[1]);
            LBCheck([NSString stringWithFormat:@"the item's %@ tab: its row's form in the inspector", form[0]],
                    [pages.selectedTabViewItem.identifier isEqual:@"screen"] && [control isDescendantOf:workspace.inspectorPane], control);
        }
        [card.cardTabs selectTabViewItemWithIdentifier:@"units"];
        LBSpin();
        LBCheck(@"the item's Units tab: No Selection in the inspector", [pages.selectedTabViewItem.identifier isEqual:@"none"],
                pages.selectedTabViewItem.identifier);
        [card.cardTabs selectTabViewItemWithIdentifier:@"stock"];
        LBSpin();
        /* Stock's Items, the bolt chosen: a quick look at it in the
           inspector. */
        LBShown(stock);
        [stock.tabs selectTabViewItemWithIdentifier:@"items"];
        LBSpin();
        for (StockItem *each in stock.itemList.arrangedObjects) {
            if ([each.objectID isEqual:bolt.objectID]) [stock.itemList setSelectedObjects:@[ each ]];
        }
        LBSpin();
        NSTextField *name = (NSTextField *)LBControl(workspace.inspectorPane, @"ql-items-0");
        LBCheck(@"Stock's Items, the bolt chosen: its quick look in the inspector", [pages.selectedTabViewItem.identifier isEqual:@"screen"]
                    && [name.stringValue isEqualToString:@"Bolt"], name.stringValue);
        LBShown(card);
    }
    LBType(boltWindow, @"itemPriceValue", @"0.5");
    LBChoose(boltWindow, @"itemCategory", @"Fasteners");
    LBChoose(boltWindow, @"itemSupplier", @"Parts Ltd");
    LBSavedIn(card, @"its price, category and supplier saved");
    /* The card's save merged into Stock's screen (its context the main
       one's child too): the price there as saved, and nothing there to
       save, though its bindings observe what the new objects reached. */
    {
        StockItem *listed = (StockItem *)[stock.context existingObjectWithID:bolt.objectID error:NULL];
        LBCheck(@"the card's save merged into Stock's screen: the bolt's price there, nothing there to save",
                LBIs(listed.priceAmount, @"0.5") && !stock.context.lb_hasUnsavedChanges, stock.context.lb_unsavedChanges);
    }
    StockItem *keptBolt = LBServerOf(bolt);
    UDQuantityField *price = (UDQuantityField *)LBControl(boltWindow.contentView, @"itemPrice");
    LBCheck(@"its price's currency beside it, to choose from: the catalog's USD, saved", [price isKindOfClass:[UDQuantityField class]]
                && [price.unitBox.stringValue isEqualToString:@"USD"] && price.unitBox.numberOfItems > 1,
            price.unitBox.stringValue);
    LBCheck(@"its price kept, in the catalog's currency; its category; its SKU given, GAR-00001", LBIs(keptBolt.priceAmount, @"0.5")
                && [keptBolt.priceCurrency isEqualToString:@"USD"] && [keptBolt.category.categoryName isEqualToString:@"Fasteners"]
                && [keptBolt.sku isEqualToString:@"GAR-00001"],
            [NSString stringWithFormat:@"%@ %@ %@", keptBolt.priceAmount, keptBolt.priceCurrency, keptBolt.sku]);
    LBCheck(@"bought from Parts Ltd: its supplier item, preferred", [keptBolt.preferredSupplierItem.supplier.lbTitle isEqualToString:@"Parts Ltd"],
            keptBolt.preferredSupplierItem);
    LBStockCardSteps(card);
    [card.cardTabs selectTabViewItemWithIdentifier:@"stock"];
    LBSpin();
    LBChoose(boltWindow, @"stockAt", @"Main / Default");
    LBMoveStock(card, @"adjust", @"20", @"Opening");
    LBCheck(@"20 bolts brought in: on hand, held at Default, the move listed", LBIs(bolt.totalQuantity, @"20") && card.holdings.count == 1
                && card.moves.count == 1 && [[card.moves.firstObject lbWhat] isEqualToString:@"Adjustment: Opening"],
            card.lastError ?: bolt.totalQuantity);
    NSString *onHand = [(NSTextField *)LBControl(boltWindow.contentView, @"itemTotalQuantity") stringValue];
    LBCheck(@"its window shows them: On hand 20", [onHand isEqualToString:@"20"], onHand);
    LBChoose(boltWindow, @"stockTo", @"Garage / Shelf A");
    LBMoveStock(card, @"transfer", @"5", nil);
    LBCheck(@"Transfer: its sheet, RequestTransfer, 5 from Default to Shelf A", boltWindow.attachedSheet == card.requestPanel
                && [card.requestForm.session.form.name isEqualToString:@"RequestTransfer"] && LBIs([card.requestForm valueForKey:@"transferQuantity"], @"5")
                && [[[card.requestForm valueForKey:@"transferTo"] lbTitle] isEqualToString:@"Garage / Shelf A"],
            card.lastError ?: card.requestForm);
    LBClick(card.requestPanel, @"submitRequest");
    NSArray *asked = LBServerObjects([StockTransfer class], [NSPredicate predicateWithFormat:@"stockItem.id == %@", bolt.id]);
    StockTransfer *transfer = asked.firstObject;
    LBCheck(@"asked for, nothing moved yet: requested, one holding", asked.count == 1 && [transfer.transferState isEqualToString:@"Requested"]
                && card.holdings.count == 1 && !boltWindow.attachedSheet,
            card.lastError ?: asked);
    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = transfer ? LBTasksOf(tasks, transfer, @[ @"Move the stock" ]) : @[];
    LBCheck(@"transfer stock started: Move the stock, a keeper's of where it goes from", [names isEqualToArray:@[ @"Move the stock" ]],
            tasks.messageLabel.stringValue ?: names);
    NSUInteger row = NSNotFound;
    for (NSUInteger i = 0; i < tasks.openTasks.count && row == NSNotFound; i++) {
        if ([tasks.openTasks[i].businessKey isEqualToString:transfer.id.UUIDString]) row = i;
    }
    if (row != NSNotFound) {
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        LBStockItemWindowController *mover = (LBStockItemWindowController *)tasks.stepWindow;
        mover.quiet = YES;
        LBCheck(@"opened in the item's window, MoveStock's sheet at once", [mover isKindOfClass:[LBStockItemWindowController class]]
                    && mover.window.attachedSheet == mover.movePanel && [mover.moveForm.session.form.name isEqualToString:@"MoveStock"],
                mover.lastError ?: mover.moveForm);
        LBChoose(mover.movePanel, @"moveState", @"Moved");
        LBClick(mover.movePanel, @"submitMove");
        names = LBTasksOf(tasks, transfer, @[]);
        LBCheck(@"moved: its task done", names.count == 0 && !mover.window.attachedSheet, mover.lastError ?: names);
        [mover close];
    }
    [tasks close];
    LBShown(card);
    [card readAgain];
    LBCheck(@"5 moved to Garage / Shelf A: two holdings, 20 on hand still", card.holdings.count == 2 && LBIs(bolt.totalQuantity, @"20"),
            card.lastError ?: [card.holdings valueForKey:@"lbLocationTitle"]);
    LBMoveStock(card, @"adjust", @"-25", @"Lost");
    LBCheck(@"25 lost of the 15 at Default refused, in the procedure's words", [card.lastError.localizedDescription containsString:@"holds 15"]
                                                                                 && LBIs(bolt.totalQuantity, @"20"),
            card.lastError);
    LBSpin();
    StockItem *listed = [stock.items filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"itemName == 'Bolt'"]].firstObject;
    LBCheck(@"the stock window told: it lists the bolts, 20 on hand", LBIs(listed.totalQuantity, @"20"), listed.totalQuantity);
    LBSnapshot(boltWindow, @"stock-item");
    [card close];

    card = LBAddStockItem(stock, @"Bracket");
    StockItem *bracket = card.item;
    LBChoose(card.window, @"stockAt", @"Main / Default");
    LBMoveStock(card, @"adjust", @"5", @"Opening");
    [card close];
    card = LBAddStockItem(stock, @"Mount");
    StockItem *mount = card.item;
    NSArray *offered = [card.components valueForKey:@"itemName"];
    LBCheck(@"a kit takes the catalog's other items", [offered containsObject:@"Bolt"] && ![offered containsObject:@"Mount"], offered);
    [card.cardTabs selectTabViewItemWithIdentifier:@"recipe"];
    LBSpin();
    LBClick(card.window, @"addKitLine");
    LBChoose(card.window, @"kitComponent", @"Bolt");
    LBClick(card.window, @"addKitLine");
    LBChoose(card.window, @"kitComponent", @"Bracket");
    LBSavedIn(card, @"its recipe saved");
    LBCheck(@"its recipe: a bolt and a bracket; it can make 5", card.kitLines.count == 2 && LBIs(mount.makeable, @"5"), mount.makeable);
    [card.cardTabs selectTabViewItemWithIdentifier:@"stock"];
    LBSpin();
    LBChoose(card.window, @"stockAt", @"Main / Default");
    LBMoveStock(card, @"assemble", @"2", nil);
    LBCheck(@"two assembled at Default: 2 mounts, 18 bolts, 3 brackets", LBIs(mount.totalQuantity, @"2")
                && LBIs([LBServerOf(bolt) totalQuantity], @"18") && LBIs([LBServerOf(bracket) totalQuantity], @"3"),
            card.lastError ?: mount.totalQuantity);
    [card close];

    LBStockOrderSteps(stock, bolt, bracket);
    LBStockLookingBackSteps(stock, bolt, bracket);
    [stock.tabs selectTabViewItemWithIdentifier:@"items"];
    LBSpin();
    LBType(window, @"itemSearch", @"mo");
    [stock search:nil];
    LBCheck(@"the list searched: Mount alone", [[stock.itemList.arrangedObjects valueForKey:@"itemName"] isEqualToArray:@[ @"Mount" ]],
            [stock.itemList.arrangedObjects valueForKey:@"itemName"]);
    LBType(window, @"itemSearch", @"");
    [stock search:nil];
    /* Each item chosen in turn: the inspector's price is its own, the
       first's not kept. */
    {
        NSTextField *price = (NSTextField *)LBControl([LBWorkspace current].inspectorPane, @"ql-items-5");
        NSMutableArray *wrong = [NSMutableArray array];
        for (StockItem *each in stock.itemList.arrangedObjects) {
            [stock.itemList setSelectedObjects:@[ each ]];
            LBSpin();
            NSString *shown = price.stringValue ?: @"";
            NSString *its = each.priceAmount ? [price.formatter stringForObjectValue:each.priceAmount] : @"";
            if (![shown isEqualToString:its]) [wrong addObject:[NSString stringWithFormat:@"%@: %@ for %@", each.itemName, shown, its]];
        }
        LBCheck(@"each item chosen: its own price in the inspector", price && [stock.itemList.arrangedObjects count] > 1 && !wrong.count,
                wrong);
    }
    LBSnapshot(window, @"stock-items");
    LBPartsSteps(controller, stock, bolt);
    [stock close];
}

/* A service's parts on the desktop: in the logbook's window, a service of a
   vehicle (one made where there is none) uses 2 bolts of Main / Default
   through its Parts panel; saved, the server ships them, and the stock
   window is told. More than is held: refused at saving, in the procedure's
   words. */
static void LBPartsSteps(LBMainWindowController *controller, LBStockWindowController *stock, StockItem *bolt) {
    NSWindow *window = controller.window;
    controller.quiet = YES;
    /* Back to the logbook: the vehicle's page. */
    [controller.workspace showLogbook];
    LBSpin();
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    if (![controller.vehicles.arrangedObjects count]) {
        [tabs selectTabViewItemWithIdentifier:@"vehicle"];
        LBSpin();
        LBAddAsset(window, @{ @"newAssetName": @"Workshop van", @"newAssetMake": @"Ford", @"newAssetModel": @"Transit",
                              @"newAssetYear": @"2019", @"newAssetFuel": @"Diesel" });
    }
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    Service *service = (Service *)LBAddRecord(controller, [Service class]);
    LBType(window, @"ServiceGarage", @"Our workshop");
    LBChoose(window, @"ServiceKind", @"Corrective, deferred");
    LBType(window, @"ServiceMileageValue", @"90000");
    LBType(window, @"ServiceMileageUnit", @"km");
    NSDecimalNumber *before = [LBServerOf(bolt) totalQuantity];
    LBClick(window, @"ServiceParts");
    LBPartsPanelController *parts = controller.partsPanel;
    LBCheck(@"its Parts panel", parts.window.isVisible && parts.event == service, nil);
    parts.quiet = YES;
    /* Corner Workshop's Main / Default: said with its catalog's name where
       another catalog (the imported bike parts) has one too. */
    NSPopUpButton *from = (NSPopUpButton *)LBControl(parts.window.contentView, @"partsFrom");
    LBChoose(parts.window, @"partsFrom", [from indexOfItemWithTitle:@"Corner Workshop: Main / Default"] >= 0 ? @"Corner Workshop: Main / Default"
                                                                                                    : @"Main / Default");
    LBChoose(parts.window, @"partItem", @"Bolt");
    LBType(parts.window, @"partQuantity", @"2");
    LBClick(parts.window, @"usePart");
    SaleLine *used = parts.parts.firstObject;
    LBCheck(@"2 bolts used, of Main / Default, at their price", parts.parts.count == 1 && LBIs(used.quantity, @"2")
                && [service.lb_partsSale.shipsFrom.lbTitle isEqualToString:@"Main / Default"],
            parts.lastError ?: parts.parts);
    LBClick(parts.window, @"partsDone");
    id kept = LBSaved(controller, service, @"the service saved, its parts with it");
    SaleOrder *sale = [LBServerObjects([SaleOrder class], [NSPredicate predicateWithFormat:@"id == %@", service.lb_partsSale.id]) firstObject];
    NSDecimalNumber *after = [LBServerOf(bolt) totalQuantity];
    LBCheck(@"the server shipped them as it saved: 2 bolts fewer", kept && sale.shipments.count == 1
                && [after compare:[before decimalNumberBySubtracting:[NSDecimalNumber decimalNumberWithString:@"2"]]] == NSOrderedSame,
            [NSString stringWithFormat:@"%@ -> %@, %lu shipments", before, after, (unsigned long)sale.shipments.count]);
    LBSpin();
    StockItem *listed = [stock.items filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"itemName == 'Bolt'"]].firstObject;
    LBCheck(@"the stock window told: it lists the bolts left", [listed.totalQuantity compare:after] == NSOrderedSame, listed.totalQuantity);

    /* One fewer used after all: it comes back, a return of the sale. */
    LBChooseRecord(controller, service);
    LBClick(window, @"ServiceParts");
    parts = controller.partsPanel;
    parts.quiet = YES;
    [parts.partList setSelectedObjects:@[ parts.parts.firstObject ]];
    LBType(parts.window, @"partQuantity", @"1");
    LBClick(parts.window, @"setUsed");
    LBCheck(@"1 used after all, in the panel", parts.parts.count == 1 && LBIs(parts.parts.firstObject.lb_kept, @"1"),
            parts.lastError ?: parts.parts);
    LBClick(parts.window, @"partsDone");
    kept = LBSaved(controller, service, @"the service saved again");
    sale = [LBServerObjects([SaleOrder class], [NSPredicate predicateWithFormat:@"id == %@", service.lb_partsSale.id]) firstObject];
    CustomerReturn *back = sale.customerReturns.anyObject;
    NSDecimalNumber *returned = [LBServerOf(bolt) totalQuantity];
    LBCheck(@"the server has its return, not used, and the bolt back", kept && [back.returnReason isEqualToString:@"Not used"]
                && [returned compare:[after decimalNumberByAdding:[NSDecimalNumber one]]] == NSOrderedSame,
            [NSString stringWithFormat:@"%@ -> %@, %@", after, returned, back.returnReason]);

    service = (Service *)LBAddRecord(controller, [Service class]);
    LBType(window, @"ServiceGarage", @"Our workshop");
    LBChoose(window, @"ServiceKind", @"Corrective, deferred");
    LBType(window, @"ServiceMileageValue", @"90100");
    LBType(window, @"ServiceMileageUnit", @"km");
    LBClick(window, @"ServiceParts");
    parts = controller.partsPanel;
    parts.quiet = YES;
    /* Corner Workshop's Main / Default: said with its catalog's name where
       another catalog (the imported bike parts) has one too. */
    from = (NSPopUpButton *)LBControl(parts.window.contentView, @"partsFrom");
    LBChoose(parts.window, @"partsFrom", [from indexOfItemWithTitle:@"Corner Workshop: Main / Default"] >= 0 ? @"Corner Workshop: Main / Default"
                                                                                                    : @"Main / Default");
    LBChoose(parts.window, @"partItem", @"Bolt");
    LBType(parts.window, @"partQuantity", @"100");
    LBClick(parts.window, @"usePart");
    LBClick(parts.window, @"partsDone");
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"100 bolts used, of the few there: refused at saving, in the procedure's words",
            controller.lastError && [controller.lastError.localizedDescription containsString:@"holds"], controller.lastError);
    LBMenuCommand(window, @selector(revertChanges:));
    LBReservedPartsSteps(controller, bolt);
}

/* A work order's parts reserved as it is planned (WorkOrder.xib's Plan,
   its Parts…): committed on the server, not shipped; shipped once done. */
static void LBReservedPartsSteps(LBMainWindowController *controller, StockItem *bolt) {
    NSManagedObjectContext *context = controller.context;
    Asset *asset = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"reserving: an asset chosen", asset != nil, nil);
    if (!asset) return;
    Service *order = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Service class]) inManagedObjectContext:context];
    order.id = [NSUUID UUID];
    order.vehicle = (Vehicle *)asset;
    order.enteredBy = controller.store.user;
    order.currency = @"EUR";
    order.workState = LBWorkDraft;
    order.title = @"Loose bracket";
    order.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:context];
    LBCheck(@"a work order to reserve parts for, saved as a draft", [controller saveChanges], controller.lastError);
    LBTasksWindowController *tasks = LBTasksWindow();
    LBTasksOf(tasks, order, @[ @"Plan the work" ]);
    LBWorkOrderWindowController * (^open)(void) = ^LBWorkOrderWindowController *(void) {
        for (NSUInteger i = 0; i < tasks.openTasks.count; i++) {
            if (![tasks.openTasks[i].businessKey isEqualToString:order.id.UUIDString]) continue;
            LBShown(tasks);
            [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
            LBClick(LBShown(tasks), @"open");
            LBWorkOrderWindowController *window = (LBWorkOrderWindowController *)tasks.stepWindow;
            window.quiet = YES;
            return [window isKindOfClass:[LBWorkOrderWindowController class]] ? window : nil;
        }
        return nil;
    };
    LBWorkOrderWindowController *planning = open();
    LBCheck(@"its Plan sheet", planning && planning.window.attachedSheet == planning.planPanel, planning.lastError);
    if (!planning) return;
    NSDecimalNumber *held = [LBServerOf(bolt) totalQuantity];
    NSDecimalNumber *committed = [LBServerOf(bolt) committed] ?: [NSDecimalNumber zero];
    LBClick(planning.planPanel, @"planParts");
    LBPartsPanelController *parts = planning.partsPanel;
    LBCheck(@"Plan's Parts…: the parts panel, of the order, its title Parts reserved for",
            parts.window.isVisible && parts.event == planning.service && [parts.window.title hasPrefix:@"Parts reserved for"],
            parts.window.title);
    if (!parts) return;
    parts.quiet = YES;
    NSPopUpButton *from = (NSPopUpButton *)LBControl(parts.window.contentView, @"partsFrom");
    LBChoose(parts.window, @"partsFrom", [from indexOfItemWithTitle:@"Corner Workshop: Main / Default"] >= 0 ? @"Corner Workshop: Main / Default"
                                                                                                    : @"Main / Default");
    LBChoose(parts.window, @"partItem", @"Bolt");
    LBType(parts.window, @"partQuantity", @"3");
    LBClick(parts.window, @"usePart");
    LBCheck(@"3 bolts in the panel", parts.parts.count == 1 && LBIs(parts.parts.firstObject.quantity, @"3"), parts.lastError ?: parts.parts);
    LBClick(parts.window, @"partsDone");
    [planning.planForm setValue:LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], nil) forKey:@"plannedDate"];
    LBChoose(planning.planPanel, @"planAssignee", controller.store.user.lbTitle);
    LBChoose(planning.planPanel, @"planState", @"Planned");
    LBClick(planning.planPanel, @"submitPlan");
    Service *there = LBServerOf(order);
    SaleOrder *sale = there.partsSale;
    StockItem *bolts = LBServerOf(bolt);
    LBCheck(@"planned: on the server its 3 bolts reserved, its sale confirmed, none shipped; 3 more committed, as many held; the panel closed",
            [there.workState isEqualToString:@"Planned"] && [sale.orderState isEqualToString:@"Confirmed"] && sale.shipments.count == 0
                && [bolts.committed compare:[committed decimalNumberByAdding:[NSDecimalNumber decimalNumberWithString:@"3"]]] == NSOrderedSame
                && [bolts.totalQuantity compare:held] == NSOrderedSame && !planning.partsPanel,
            planning.lastError ?: [NSString stringWithFormat:@"%@ %@ %lu shipments, committed %@ -> %@, held %@ -> %@", there.workState,
                                                             sale.orderState, (unsigned long)sale.shipments.count, committed,
                                                             bolts.committed, held, bolts.totalQuantity]);
    [planning close];
    LBTasksOf(tasks, order, @[ @"Do the work" ]);
    LBWorkOrderWindowController *doing = open();
    LBCheck(@"its Do sheet", doing && doing.window.attachedSheet == doing.doPanel, doing.lastError);
    if (!doing) return;
    [doing.doForm setValue:[NSDate dateWithTimeIntervalSinceNow:-60] forKey:@"timestamp"];
    LBType(doing.doPanel, @"doMileageValue", @"90200");
    LBType(doing.doPanel, @"doMileageUnit", @"km");
    LBChoose(doing.doPanel, @"doDriver", controller.store.user.lbTitle);
    LBChoose(doing.doPanel, @"doState", @"Done");
    LBClick(doing.doPanel, @"submitDo");
    there = LBServerOf(order);
    /* Its sale fetched afresh: the server's context may hold the one it read
       before the shipment. */
    sale = [LBServerObjects([SaleOrder class], [NSPredicate predicateWithFormat:@"id == %@", order.lb_partsSale.id]) firstObject];
    bolts = LBServerOf(bolt);
    LBCheck(@"done: its 3 bolts shipped, as many fewer held, none of them committed",
            sale.shipments.count == 1
                && [bolts.totalQuantity compare:[held decimalNumberBySubtracting:[NSDecimalNumber decimalNumberWithString:@"3"]]] == NSOrderedSame
                && [bolts.committed ?: [NSDecimalNumber zero] compare:committed] == NSOrderedSame,
            doing.lastError ?: [NSString stringWithFormat:@"%@ %lu shipments, held %@, committed %@", there.workState,
                                                          (unsigned long)sale.shipments.count, bolts.totalQuantity, bolts.committed]);
    [doing close];
}

static void LBKindSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();

    Expense *expense = (Expense *)LBAddRecord(controller, [Expense class]);
    LBChoose(window, @"ExpenseKind", @"Car wash");
    LBType(window, @"ExpenseMileageValue", @"14100");
    LBType(window, @"ExpenseTotalValue", @"12.50");
    LBType(window, @"ExpenseChargedValue", @"13.90");
    LBType(window, @"ExpenseChargedUnit", @"USD");
    Expense *keptExpense = LBSaved(controller, expense, @"the expense saved");
    LBCheck(@"the server has it: its kind, odometer, cost and what was charged",
            [keptExpense.expenseKind.name isEqualToString:@"Car wash"] && LBIs(keptExpense.mileageQuantity, @"14100")
                && LBIs(keptExpense.totalAmount, @"12.5") && LBIs(keptExpense.chargedAmount, @"13.9")
                && [keptExpense.chargedCurrency isEqualToString:@"USD"],
            keptExpense);
    LBChooseRecord(controller, expense);
    LBType(window, @"ExpenseTotalValue", @"15");
    keptExpense = LBSaved(controller, expense, @"the expense corrected");
    LBCheck(@"the server has the cost corrected", LBIs(keptExpense.totalAmount, @"15"), keptExpense.totalAmount);

    Trip *trip = (Trip *)LBAddRecord(controller, [Trip class]);
    LBType(window, @"TripMileageValue", @"14200");
    LBType(window, @"TripPlace", @"Berlin");
    LBType(window, @"TripDistanceValue", @"14450");
    LBType(window, @"TripWentTo", @"Hamburg");
    LBType(window, @"TripPurpose", @"Delivery");
    Trip *keptTrip = LBSaved(controller, trip, @"the trip saved");
    LBCheck(@"the server has it, from and to", [keptTrip.place isEqualToString:@"Berlin"] && [keptTrip.wentToPlace isEqualToString:@"Hamburg"]
                && LBIs(keptTrip.distanceQuantity, @"14450"),
            keptTrip);
    LBChooseRecord(controller, trip);
    LBType(window, @"TripPurpose", @"Customer visit");
    keptTrip = LBSaved(controller, trip, @"the trip corrected");
    LBCheck(@"the server has its purpose corrected", [keptTrip.purpose isEqualToString:@"Customer visit"], keptTrip.purpose);

    Income *income = (Income *)LBAddRecord(controller, [Income class]);
    LBType(window, @"IncomeKind", @"Delivery fee");
    LBType(window, @"IncomeEarnedValue", @"80");
    LBType(window, @"IncomeEarnedUnit", @"EUR");
    LBChoose(window, @"IncomeTrip", trip.lbTitle);
    Income *keptIncome = LBSaved(controller, income, @"the income saved");
    LBCheck(@"the server has it, for the trip", [keptIncome.incomeKind isEqualToString:@"Delivery fee"] && LBIs(keptIncome.earnedAmount, @"80")
                && [keptIncome.trip.id isEqual:trip.id],
            keptIncome);
    LBChooseRecord(controller, trip);
    NSTextField *earned = (NSTextField *)LBControl(window.contentView, @"TripIncomeValue");
    NSComboBox *earnedIn = (NSComboBox *)LBControl(window.contentView, @"TripIncomeUnit");
    LBCheck(@"the trip shows what it earned, from its form", [[NSDecimalNumber decimalNumberWithString:earned.stringValue] isEqual:[NSDecimalNumber decimalNumberWithString:@"80"]]
                && [earnedIn.stringValue isEqualToString:@"EUR"],
            ([NSString stringWithFormat:@"%@ %@", earned.stringValue, earnedIn.stringValue]));
    LBChooseRecord(controller, income);
    LBType(window, @"IncomeEarnedValue", @"90");
    keptIncome = LBSaved(controller, income, @"the income corrected");
    LBCheck(@"the server has it corrected", LBIs(keptIncome.earnedAmount, @"90"), keptIncome.earnedAmount);

    TyreSet *tyres = (TyreSet *)LBAddRecord(controller, [TyreSet class]);
    LBType(window, @"TyreSetName", @"Winter set");
    LBChoose(window, @"TyreSetSeason", @"Winter");
    LBType(window, @"TyreSetModel", @"Alpin 6");
    LBType(window, @"TyreSetSize", @"205/55 R16");
    LBTypeDay(window, @"TyreSetDate", LBDay([NSDate date]));
    LBType(window, @"TyreSetTotalValue", @"400");
    LBType(window, @"TyreSetTotalUnit", @"EUR");
    TyreSet *keptTyres = LBSaved(controller, tyres, @"the tyre set saved");
    LBCheck(@"the server has it, bought for 400", [keptTyres.tyreSetName isEqualToString:@"Winter set"] && keptTyres.date
                && LBIs(keptTyres.totalAmount, @"400"),
            keptTyres);
    LBChooseRecord(controller, tyres);
    LBType(window, @"TyreSetModel", @"Alpin 7");
    keptTyres = LBSaved(controller, tyres, @"the tyre set corrected");
    LBCheck(@"the server has its model corrected", [keptTyres.tyreModel isEqualToString:@"Alpin 7"], keptTyres.tyreModel);

    TyreChange *change = (TyreChange *)LBAddRecord(controller, [TyreChange class]);
    LBType(window, @"TyreChangeMileageValue", @"14500");
    LBChoose(window, @"TyreChangeTyreSet", @"Winter set");
    LBType(window, @"TyreChangeTread", @"7.5");
    TyreChange *keptChange = LBSaved(controller, change, @"the tyre change saved");
    LBCheck(@"the server has it: the set fitted, its tread", [keptChange.tyreSet.id isEqual:tyres.id] && LBIs(keptChange.tread, @"7.5"),
            keptChange);
    LBChooseRecord(controller, change);
    LBType(window, @"TyreChangeTread", @"7");
    keptChange = LBSaved(controller, change, @"the tyre change corrected");
    LBCheck(@"the server has its tread corrected", LBIs(keptChange.tread, @"7"), keptChange.tread);

    Document *document = (Document *)LBAddRecord(controller, [Document class]);
    LBType(window, @"DocumentKind", @"Insurance");
    LBType(window, @"DocumentIssuer", @"Allianz");
    LBType(window, @"DocumentNumber", @"P-1234");
    LBTypeDay(window, @"DocumentDate", LBDay([NSDate date]));
    LBTypeDay(window, @"DocumentExpires", LBAddMonths(LBDay([NSDate date]), 12));
    LBType(window, @"DocumentTotalValue", @"300");
    LBType(window, @"DocumentTotalUnit", @"EUR");
    Document *keptDocument = LBSaved(controller, document, @"the document saved");
    LBCheck(@"the server has it, issued today, valid a year", [keptDocument.issuer isEqualToString:@"Allianz"]
                && [keptDocument.date isEqualToDate:LBDay([NSDate date])]
                && [keptDocument.expiresOnDate isEqualToDate:LBAddMonths(LBDay([NSDate date]), 12)] && LBIs(keptDocument.totalAmount, @"300"),
            [NSString stringWithFormat:@"%@ to %@", keptDocument.date, keptDocument.expiresOnDate]);
    LBChooseRecord(controller, document);
    LBType(window, @"DocumentNumber", @"P-1235");
    keptDocument = LBSaved(controller, document, @"the document corrected");
    LBCheck(@"the server has its number corrected", [keptDocument.documentNumber isEqualToString:@"P-1235"], keptDocument.documentNumber);

    MeterReading *reading = (MeterReading *)LBAddRecord(controller, [MeterReading class]);
    LBType(window, @"MeterReadingMileageValue", @"14600");
    MeterReading *keptReading = LBSaved(controller, reading, @"the meter reading saved");
    LBCheck(@"the server has it", LBIs(keptReading.mileageQuantity, @"14600"), keptReading);
    LBChooseRecord(controller, reading);
    LBType(window, @"MeterReadingMileageValue", @"14650");
    keptReading = LBSaved(controller, reading, @"the meter reading corrected");
    LBCheck(@"the server has it corrected", LBIs(keptReading.mileageQuantity, @"14650"), keptReading.mileageQuantity);

    /* A file attached to it, saved; then removed. */
    NSURL *file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"odometer.txt"]];
    [[@"14650 km" dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file atomically:YES];
    NSError *error = nil;
    LBCheck(@"a file attached to it", [controller attachFileAtURL:file toRecord:reading error:&error] != nil, error);
    LBSaved(controller, reading, @"saved with it");
    NSArray *files = LBServerObjects([Attachment class], [NSPredicate predicateWithFormat:@"%K == %@",
                                                                       NSStringFromSelector(@selector(fileName)), @"odometer.txt"]);
    LBCheck(@"the server has the file", files.count == 1 && [[files.firstObject content] length] == 8, files);
    LBCheck(@"listed beside it, saved", [[controller.attachments.arrangedObjects valueForKey:NSStringFromSelector(@selector(fileName))]
                                            isEqualToArray:@[ @"odometer.txt" ]],
            controller.attachments.arrangedObjects);
    [controller.attachments setSelectionIndex:0];
    LBSpin();
    NSButton *removeFile = (NSButton *)LBControl(window.contentView, @"removeAttachment");
    LBCheck(@"Remove enabled for the file chosen", removeFile.isEnabled,
            [NSString stringWithFormat:@"canRemove %d, chosen %lu of %lu, button %@", controller.attachments.canRemove,
                                       (unsigned long)controller.attachments.selectionIndexes.count,
                                       (unsigned long)[controller.attachments.arrangedObjects count], removeFile]);
    LBClick(window, @"removeAttachment");
    LBSaved(controller, reading, @"saved without it");
    LBCheck(@"the server has it no more", [LBServerObjects([Attachment class], [NSPredicate predicateWithFormat:@"%K == %@",
                                                                                 NSStringFromSelector(@selector(fileName)), @"odometer.txt"])
                                              count] == 0,
            nil);

    Inspection *inspection = (Inspection *)LBAddRecord(controller, [Inspection class]);
    LBType(window, @"InspectionMileageValue", @"14700");
    LBChoose(window, @"InspectionChecklist", @"Monthly check");
    LBSpin();
    NSArray *rows = controller.answersController.answers.arrangedObjects;
    LBCheck(@"its checklist's questions, in order, to answer: the form's rows", rows.count == 3
                && [[rows[0] valueForKeyPath:@"question.questionText"] isEqualToString:@"Which lights are out?"],
            [rows valueForKeyPath:@"question.questionText"]);
    NSTableView *answers = (NSTableView *)LBControl(window.contentView, @"answersTable");
    [answers selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBSpin();
    NSTableView *options = (NSTableView *)LBControl(window.contentView, @"answerOptionsTable");
    LBCheck(@"an any-of question offers its options, the form's choices of its question's", options.numberOfRows == 2, @(options.numberOfRows));
    NSUInteger low = [[controller.answersController.answerOptions.arrangedObjects valueForKey:@"optionText"] indexOfObject:@"Low beams"];
    LBCheck(@"its options listed: Low beams among them", low != NSNotFound,
            [controller.answersController.answerOptions.arrangedObjects valueForKey:@"optionText"]);
    if (low != NSNotFound) [options selectRowIndexes:[NSIndexSet indexSetWithIndex:low] byExtendingSelection:NO];
    LBSpin();
    LBCheck(@"an option chosen: the answer's", [[rows[0] valueForKey:@"options"] count] == 1, [rows[0] valueForKey:@"options"]);
    [answers selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    LBSpin();
    /* Read again, as a sync's end does: the answer chosen stays chosen. */
    [controller readAgain];
    LBSpin();
    LBCheck(@"the answer chosen stays chosen as the inspection is read again", controller.answersController.answers.selectionIndex == 1,
            @(controller.answersController.answers.selectionIndex));
    LBChoose(window, @"answerYesNo", @"Yes");
    [rows[1] setValue:@"front left worn" forKey:@"note"];
    /* The battery measured, 76% (below its 80): typed in its row. */
    [answers selectRowIndexes:[NSIndexSet indexSetWithIndex:2] byExtendingSelection:NO];
    LBSpin();
    [answers editColumn:[answers columnWithIdentifier:@"reading"] row:2 withEvent:nil select:YES];
    LBTypeInRow(window, @"the battery's reading", @"76");
    LBCheck(@"answered: an option chosen, and yes", [[[rows[0] valueForKey:@"options"] valueForKey:@"optionText"] isEqualToArray:@[ @"Low beams" ]]
                && [[rows[1] valueForKey:@"yesNo"] isEqualToString:@"Yes"],
            ([NSString stringWithFormat:@"%@ %@", [[rows[0] valueForKey:@"options"] valueForKey:@"optionText"], [rows[1] valueForKey:@"yesNo"]]));
    Inspection *keptInspection = LBSaved(controller, inspection, @"the inspection saved");
    NSMutableDictionary *said = [NSMutableDictionary dictionary];
    for (Answer *answer in keptInspection.answers) {
        said[answer.question.questionText ?: @"?"] = answer.yesNo ?: [[answer.options valueForKey:@"optionText"] anyObject] ?: answer.reading.stringValue ?: @"";
    }
    LBCheck(@"the server has its answers", [said isEqualToDictionary:(@{ @"Which lights are out?": @"Low beams", @"Are the tyres fine?": @"Yes",
                                                                          @"Battery health": @"76" })],
            said);
    WorkRequest *wanted = [LBServerObjects([WorkRequest class], [NSPredicate predicateWithFormat:@"answer.inspection == %@", keptInspection])
        firstObject];
    LBCheck(@"the battery below its limit: a work request raised, Battery replacement", [wanted.title isEqualToString:@"Battery replacement"],
            wanted.title);
    LBChooseRecord(controller, inspection);
    [answers selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    LBSpin();
    LBChoose(window, @"answerYesNo", @"No");
    keptInspection = LBSaved(controller, inspection, @"the inspection corrected");
    NSString *tyresFine = nil;
    for (Answer *answer in LBServerObjects([Answer class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(inspection)),
                                                                          keptInspection])) {
        if ([answer.question.questionText isEqualToString:@"Are the tyres fine?"]) tyresFine = answer.yesNo;
    }
    LBCheck(@"the server has the answer corrected", [tyresFine isEqualToString:@"No"], tyresFine);

    /* The first fill-up, corrected: what was charged for it, in dollars. */
    FillUp *fillUp = nil;
    for (Record *record in controller.records.arrangedObjects) {
        if ([record isKindOfClass:[FillUp class]]) fillUp = (FillUp *)record;
    }
    LBChooseRecord(controller, fillUp);
    LBType(window, @"FillUpChargedValue", @"65");
    LBType(window, @"FillUpChargedUnit", @"USD");
    FillUp *keptFillUp = LBSaved(controller, fillUp, @"the fill-up corrected");
    LBCheck(@"the server has what was charged", LBIs(keptFillUp.chargedAmount, @"65") && [keptFillUp.chargedCurrency isEqualToString:@"USD"],
            keptFillUp.chargedAmount);

    /* The meter reading removed, a file attached to it again: the file
       stays, of nothing, an orphan (a process clears orphans away, or asks
       about them). */
    LBChooseRecord(controller, reading);
    LBCheck(@"a file attached again", [controller attachFileAtURL:file toRecord:reading error:&error] != nil, error);
    LBSaved(controller, reading, @"saved with it");
    NSUUID *readingID = reading.id;
    LBClick(window, @"removeRecord");
    NSMutableArray *deleting = [NSMutableArray array];
    for (NSManagedObject *object in controller.store.context.deletedObjects) {
        [deleting addObject:[NSString stringWithFormat:@"%@%@", object.entity.name,
                                                       [object isKindOfClass:[Answer class]] ? [NSString stringWithFormat:@" of %@", ((Answer *)object).inspection.entity.name] : @""]];
    }
    LBMenuCommand(window, @selector(save:));
    /* Signed in, the permissions apply: a file is read through its record
       (Logbook.permissions.plist), so the orphan is no longer the user's
       to see; with no sign-in, it is there. */
    BOOL signedIn = [[NSProcessInfo processInfo].environment[@"LB_SIGN_IN_TOKENS"] length] > 0;
    NSUInteger orphans = [LBServerObjects([Attachment class], [NSPredicate predicateWithFormat:@"%K == %@ AND %K == nil",
                                                                            NSStringFromSelector(@selector(fileName)), @"odometer.txt",
                                                                            NSStringFromSelector(@selector(record))]) count];
    LBCheck(signedIn ? @"a record removed, on the server too; its file, an orphan, no longer the user's to see"
                     : @"a record removed, on the server too; its file left, an orphan", !controller.lastError
                && [LBServerObjects([MeterReading class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)),
                                                                         readingID]) count] == 0
                && orphans == (signedIn ? 0 : 1),
            [NSString stringWithFormat:@"%@ deleting %@, %lu orphans seen", controller.lastError.localizedDescription, deleting, (unsigned long)orphans]);
}

/* The view drawn into a bitmap, as it is now. */
static BOOL LBDrawn(NSView *view) {
    NSBitmapImageRep *drawn = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:drawn];
    return drawn.pixelsWide > 0;
}

/* A calendar item of nothing of Logbook's, for the view alone. */
@interface LBPlainItem : NSObject <UDCalendarItem>
@property (nonatomic, copy) NSDate *calendarDate;
@property (nonatomic, copy) NSString *calendarTitle;
@property (nonatomic, strong) NSColor *calendarColor;
@property (nonatomic) BOOL calendarAllDay;
@end

@implementation LBPlainItem
@end

@interface LBPlainItems : NSObject <UDCalendarViewDataSource>
@property (nonatomic, copy) NSArray<LBPlainItem *> *all;
@property (nonatomic, copy) NSDate *askedFrom;
@property (nonatomic, copy) NSDate *askedTo;
@end

@implementation LBPlainItems
- (NSArray<id<UDCalendarItem>> *)calendarView:(UDCalendarView *)view itemsFrom:(NSDate *)start to:(NSDate *)end {
    self.askedFrom = start;
    self.askedTo = end;
    NSMutableArray *those = [NSMutableArray array];
    for (LBPlainItem *item in _all) {
        NSDate *day = [view dayOfItem:item];
        if ([day compare:start] != NSOrderedAscending && [day compare:end] == NSOrderedAscending) [those addObject:item];
    }
    return those;
}
@end

/* UDCalendarView alone, made in code, pointed at a data source of plain
   items: what it asks for, shows, and draws in each mode. */
static void LBCalendarViewAlone(void) {
    NSCalendar *gregorian = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    gregorian.timeZone = [NSTimeZone timeZoneWithName:@"Asia/Almaty"];
    gregorian.firstWeekday = 2;
    NSDateComponents *parts = [[NSDateComponents alloc] init];
    parts.year = 2026;
    parts.month = 10;
    parts.day = 21;
    parts.hour = 9;
    parts.minute = 30;
    LBPlainItem *timed = [[LBPlainItem alloc] init];
    timed.calendarDate = [gregorian dateFromComponents:parts];
    timed.calendarTitle = @"Dentist";
    timed.calendarColor = [NSColor blueColor];
    NSCalendar *utc = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    parts.hour = 0;
    parts.minute = 0;
    parts.day = 23;
    LBPlainItem *allDay = [[LBPlainItem alloc] init];
    allDay.calendarDate = [utc dateFromComponents:parts];
    allDay.calendarTitle = @"Holiday";
    allDay.calendarColor = [NSColor redColor];
    allDay.calendarAllDay = YES;
    LBPlainItems *source = [[LBPlainItems alloc] init];
    source.all = @[ timed, allDay ];

    UDCalendarView *view = [[UDCalendarView alloc] initWithFrame:NSMakeRect(0, 0, 700, 420)];
    /* In a window of its own, never shown, as a view is drawn. */
    NSWindow *host = [[NSWindow alloc] initWithContentRect:view.frame styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered
                                                     defer:NO];
    host.releasedWhenClosed = NO;
    [host.contentView addSubview:view];
    view.calendar = gregorian;
    view.allDayTimeZone = utc.timeZone;
    view.dataSource = source;
    view.date = timed.calendarDate;
    parts.day = 23;
    LBCheck(@"alone: an all-day item's day read in its zone", [[view dayOfItem:allDay] isEqualToDate:[gregorian dateFromComponents:parts]],
            [view dayOfItem:allDay]);
    LBCheck(@"alone: a month asks for its six weeks, from a Monday", view.mode == UDCalendarModeMonth
                && [gregorian component:NSCalendarUnitWeekday fromDate:source.askedFrom] == 2
                && [gregorian components:NSCalendarUnitDay fromDate:source.askedFrom toDate:source.askedTo options:0].day == 42
                && view.items.count == 2 && LBDrawn(view),
            view.rangeTitle);
    view.mode = UDCalendarModeWeek;
    LBCheck(@"alone: a week asks for its seven days, both items in it", [gregorian components:NSCalendarUnitDay fromDate:source.askedFrom
                                                                                       toDate:source.askedTo options:0].day == 7
                && view.items.count == 2 && LBDrawn(view),
            view.rangeTitle);
    view.mode = UDCalendarModeDay;
    LBCheck(@"alone: a day, its item at its time", view.items.count == 1 && view.items.firstObject == timed && LBDrawn(view)
                && [view.rangeTitle containsString:@"21"],
            view.rangeTitle);
    [view goForward:nil];
    [view goForward:nil];
    LBCheck(@"alone: two days on, the all-day item", view.items.count == 1 && view.items.firstObject == allDay, view.rangeTitle);
    [view removeFromSuperview];
    [host close];
}

/* A quantity of nothing of Logbook's, for the field alone. */
@interface LBPlainQuantity : NSObject
@property (nonatomic, copy) NSDecimalNumber *amount;
@property (nonatomic, strong) id currency;
@end

@implementation LBPlainQuantity
@end

/* UDQuantityField alone, made in code, bound to a plain object: a unit
   typed as a code, as part of a name, or not one; the number with the
   unit's decimals; what is typed given to the object, and what the object
   has shown. */
static void LBQuantityFieldAlone(void) {
    LBPlainQuantity *quantity = [[LBPlainQuantity alloc] init];
    quantity.amount = [NSDecimalNumber decimalNumberWithString:@"12.5"];
    quantity.currency = @"EUR";
    UDCurrencies *currencies = [[UDCurrencies alloc] init];
    currencies.codes = @[ @"EUR", @"USD", @"JPY", @"GBP" ];

    UDQuantityField *field = [[UDQuantityField alloc] initWithFrame:NSMakeRect(20, 20, 240, 26)];
    field.identifier = @"alone";
    field.units = currencies;
    [field bind:@"value" toObject:quantity withKeyPath:@"amount" options:nil];
    [field bind:@"unit" toObject:quantity withKeyPath:@"currency" options:nil];
    NSWindow *host = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 280, 66) styleMask:NSWindowStyleMaskTitled
                                                   backing:NSBackingStoreBuffered defer:NO];
    host.releasedWhenClosed = NO;
    [host.contentView addSubview:field];
    [host orderBack:nil];
    LBCheck(@"quantity alone: 12.50 EUR shown", [field.valueField.stringValue isEqualToString:@"12.50"]
                && [field.unitBox.stringValue isEqualToString:@"EUR"],
            [NSString stringWithFormat:@"%@ %@", field.valueField.stringValue, field.unitBox.stringValue]);

    LBType(host, @"aloneUnit", @"yen");
    LBCheck(@"quantity alone: part of a name typed, the one currency it names taken", [quantity.currency isEqual:@"JPY"]
                && [field.unitBox.stringValue isEqualToString:@"JPY"],
            quantity.currency);
    LBCheck(@"quantity alone: yen have no decimals", [field.valueField.stringValue rangeOfCharacterFromSet:[NSCharacterSet punctuationCharacterSet]].location
                == NSNotFound,
            field.valueField.stringValue);

    LBType(host, @"aloneUnit", @"gbp");
    LBCheck(@"quantity alone: a code typed small, taken", [quantity.currency isEqual:@"GBP"], quantity.currency);

    NSComboBox *box = field.unitBox;
    [host makeFirstResponder:box];
    NSTextView *editor = (NSTextView *)[host fieldEditor:NO forObject:box];
    [editor selectAll:nil];
    [editor insertText:@"u" replacementRange:NSMakeRange(NSNotFound, 0)];
    NSInteger listed = [box.dataSource numberOfItemsInComboBox:box];
    NSString *first = listed ? [box.dataSource comboBox:box objectValueForItemAtIndex:0] : nil;
    LBCheck(@"quantity alone: what is typed lists those that have it, a code beginning with it first", listed >= 2 && listed < 4
                && [first hasPrefix:@"USD"],
            [NSString stringWithFormat:@"%ld, %@", (long)listed, first]);
    [host makeFirstResponder:nil];
    LBSpin();
    LBCheck(@"quantity alone: more than one, the currency before kept", [quantity.currency isEqual:@"GBP"]
                && [box.stringValue isEqualToString:@"GBP"] && [box.dataSource numberOfItemsInComboBox:box] == 4,
            box.stringValue);

    LBType(host, @"aloneUnit", @"XYZ");
    LBCheck(@"quantity alone: none, the currency before kept", [quantity.currency isEqual:@"GBP"], quantity.currency);

    LBType(host, @"aloneValue", @"7.5");
    LBCheck(@"quantity alone: an amount typed, given", [quantity.amount isEqual:[NSDecimalNumber decimalNumberWithString:@"7.5"]],
            quantity.amount);
    quantity.amount = [NSDecimalNumber decimalNumberWithString:@"3"];
    LBCheck(@"quantity alone: the object's amount shown, with the currency's decimals",
            [field.valueField.stringValue isEqualToString:@"3.00"], field.valueField.stringValue);

    /* Objects, said by key paths. */
    UDKeyPathUnits *distances = [[UDKeyPathUnits alloc] init];
    NSDictionary *km = @{ @"code" : @"km", @"name" : @"kilometres" };
    NSDictionary *mi = @{ @"code" : @"mi", @"name" : @"miles" };
    distances.objects = @[ km, mi ];
    distances.codeKeyPath = @"code";
    distances.nameKeyPath = @"name";
    quantity.currency = km;
    field.units = distances;
    LBType(host, @"aloneUnit", @"mile");
    LBCheck(@"quantity alone: units by key path, one found by its name", quantity.currency == mi
                && [field.unitBox.stringValue isEqualToString:@"mi"],
            quantity.currency);
    LBCheck(@"quantity alone: drawn", LBDrawn(field), nil);
    [field unbind:@"value"];
    [field unbind:@"unit"];
    [host close];
}

/* The kinds of the month's entries, a set. */
static NSSet<NSNumber *> *LBKindsOf(NSArray<LBCalendarEntry *> *entries) {
    return [NSSet setWithArray:[entries valueForKey:NSStringFromSelector(@selector(kind))]];
}

/* The Calendar tab, as a user: this month's done and cancelled reminders
   and records, each on its day; months on, the open one and what the
   schedule plans; a day chosen. */
/* Another vehicle of the user's, the Polo, and a reading of it today in
   km, both made elsewhere (at the server, as another device would); the app
   synced after. The reading's id. */
static NSUUID *LBPoloReadElsewhere(LBMainWindowController *controller) {
    NSManagedObjectContext *there = LBServerContext();
    /* What it read before, read again: the model's rules check it all. */
    for (NSManagedObject *object in there.registeredObjects.allObjects) [there refreshObject:object mergeChanges:NO];
    User *user = [LBServerObjects([User class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(email)),
                                                                  controller.store.user.email]) firstObject];
    Vehicle *polo = LBMakeAsset([Vehicle class], user, @"Volkswagen", @"Polo VI", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    polo.id = [NSUUID UUID];
    polo.vehicleName = @"Self-test Polo";
    polo.manufactureYear = 2019;
    polo.fuel = @"Petrol";
    MeterReading *read = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([MeterReading class])
                                                       inManagedObjectContext:there];
    read.id = [NSUUID UUID];
    read.vehicle = polo;
    read.enteredBy = user;
    read.driver = user;
    read.timestamp = [NSDate date];
    read.mileageQuantity = [NSDecimalNumber decimalNumberWithString:@"80000"];
    read.mileageDistanceUnit = [LBServerObjects([DistanceUnit class], [NSPredicate predicateWithFormat:@"%K == %@",
                                                                                 NSStringFromSelector(@selector(code)), @"km"]) firstObject];
    NSError *error = nil;
    LBCheck(@"another vehicle of the user's, read today, elsewhere", LBServerSaved(&error), error);
    return read.id;
}

static void LBCalendarSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"calendar"];
    LBSpin();
    LBCalendarController *calendar = controller.calendarController;
    LBClick(window, @"calendarToday");
    NSArray<LBCalendarEntry *> *month = calendar.entries;
    NSSet *kinds = LBKindsOf(month);
    LBCheck(@"this month: reminders done, cancelled, and records", [kinds containsObject:@(LBCalendarDone)]
                && [kinds containsObject:@(LBCalendarCancelled)] && [kinds containsObject:@(LBCalendarRecord)],
            [month valueForKey:NSStringFromSelector(@selector(kindText))]);
    LBCalendarEntry *done = nil;
    for (LBCalendarEntry *entry in month) {
        if (entry.kind == LBCalendarDone && [entry.title isEqualToString:@"Oil change"]) done = entry;
    }
    LBCheck(@"the oil change done by the service, whose driver is said", [done.detail hasPrefix:@"by Service"]
                && [done.detail containsString:controller.store.user.lbTitle],
            done.detail);
    NSTextField *title = (NSTextField *)LBControl(window.contentView, @"calendarTitle");
    NSTableView *list = (NSTableView *)LBControl(window.contentView, @"calendarEntries");
    LBCheck(@"its month said, its entries listed", title.stringValue.length && list.numberOfRows == (NSInteger)calendar.listed.count
                && calendar.listed.count > 0,
            title.stringValue);
    UDCalendarView *view = calendar.calendarView;
    LBCheck(@"the month drawn", LBDrawn(view), nil);
    NSDate *doneDay = [view.calendar startOfDayForDate:done.moment];
    view.chosenDay = doneDay;
    [calendar calendarView:view didChooseDay:doneDay];
    BOOL onlyThatDay = calendar.listed.count > 0;
    for (LBCalendarEntry *entry in calendar.listed) {
        if (entry.moment && ![[view.calendar startOfDayForDate:entry.moment] isEqualToDate:doneDay]) onlyThatDay = NO;
    }
    LBCheck(@"a day chosen: its entries listed, only", onlyThatDay, [calendar.listed valueForKey:NSStringFromSelector(@selector(dayText))]);
    view.chosenDay = nil;
    [calendar calendarView:view didChooseDay:nil];

    /* A week, a day: the same items at their times. */
    NSSegmentedControl *modes = (NSSegmentedControl *)LBControl(window.contentView, @"calendarMode");
    view.date = doneDay;
    [modes setSelectedSegment:UDCalendarModeWeek];
    [modes sendAction:modes.action to:modes.target];
    LBSpin();
    NSInteger days = [view.calendar components:NSCalendarUnitDay fromDate:view.rangeStart toDate:view.rangeEnd options:0].day;
    BOOL timed = NO;
    for (id<UDCalendarItem> item in view.items) {
        if (![item respondsToSelector:@selector(calendarAllDay)] || !item.calendarAllDay) timed = YES;
    }
    LBCheck(@"Week: seven days, the done service and the records at their times", view.mode == UDCalendarModeWeek && days == 7 && timed
                && LBDrawn(view) && [title.stringValue isEqualToString:view.rangeTitle],
            title.stringValue);
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-week.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    NSDate *weekStart = view.rangeStart;
    LBClick(window, @"calendarForward");
    LBCheck(@"forward a week", [view.calendar components:NSCalendarUnitDay fromDate:weekStart toDate:view.rangeStart options:0].day == 7,
            view.rangeTitle);
    LBClick(window, @"calendarBack");
    [modes setSelectedSegment:UDCalendarModeDay];
    [modes sendAction:modes.action to:modes.target];
    LBSpin();
    days = [view.calendar components:NSCalendarUnitDay fromDate:view.rangeStart toDate:view.rangeEnd options:0].day;
    LBCheck(@"Day: the day, its items listed", view.mode == UDCalendarModeDay && days == 1 && [view.rangeStart isEqualToDate:doneDay]
                && calendar.listed.count == view.items.count && view.items.count > 0 && LBDrawn(view),
            view.rangeTitle);
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-day.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    LBClick(window, @"calendarForward");
    LBCheck(@"forward a day", [view.calendar components:NSCalendarUnitDay fromDate:doneDay toDate:view.rangeStart options:0].day == 1,
            view.rangeTitle);

    /* Back to the month; a day double-clicked there is shown. */
    [modes setSelectedSegment:UDCalendarModeMonth];
    [modes sendAction:modes.action to:modes.target];
    view.date = doneDay;
    NSPoint inDay = NSZeroPoint;
    for (CGFloat y = 30; y < NSHeight(view.bounds) && NSEqualPoints(inDay, NSZeroPoint); y += 10) {
        for (CGFloat x = 10; x < NSWidth(view.bounds); x += 10) {
            if ([[view dayAtPoint:NSMakePoint(x, y)] isEqualToDate:doneDay]) {
                inDay = NSMakePoint(x, y);
                break;
            }
        }
    }
    NSPoint at = [view convertPoint:inDay toView:nil];
    NSEvent *twice = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:at modifierFlags:0 timestamp:0
                                     windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:2 pressure:1];
    [view mouseDown:twice];
    LBCheck(@"a day double-clicked in the month: that day shown, the mode said", view.mode == UDCalendarModeDay
                && [view.rangeStart isEqualToDate:doneDay] && modes.selectedSegment == UDCalendarModeDay,
            view.rangeTitle);
    [modes setSelectedSegment:UDCalendarModeMonth];
    [modes sendAction:modes.action to:modes.target];
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-calendar.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    NSMutableSet *ahead = [NSMutableSet set];
    for (NSInteger i = 0; i < 12; i++) {
        LBClick(window, @"calendarForward");
        BOOL firstPlanned = ![ahead containsObject:@(LBCalendarPlanned)] && [LBKindsOf(calendar.entries) containsObject:@(LBCalendarPlanned)];
        [ahead unionSet:LBKindsOf(calendar.entries)];
        if (firstPlanned && getenv("LB_SCREENSHOT")) {
            NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-planned.png"];
            system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
        }
    }
    LBCheck(@"months on: the open reminder, and what the schedule plans", [ahead containsObject:@(LBCalendarOpen)]
                && [ahead containsObject:@(LBCalendarPlanned)],
            ahead);
    LBClick(window, @"calendarToday");

    /* Another vehicle of the user's, read today elsewhere: All Vehicles
       shows both, each entry with its vehicle. */
    LBPoloReadElsewhere(controller);
    [controller.vehicles fetch:nil];
    LBSpin();
    [controller readAgain];
    LBClick(window, @"calendarAllVehicles");
    NSSet *vehicles = [NSSet setWithArray:[calendar.entries valueForKey:NSStringFromSelector(@selector(vehicleTitle))]];
    BOOL said = NO;
    for (id<UDCalendarItem> item in view.items) {
        if ([item.calendarTitle hasPrefix:@"Self-test Polo: "]) said = YES;
    }
    LBCheck(@"All Vehicles: both vehicles' entries in the month, each said with its vehicle",
            calendar.allVehicles && said && [vehicles containsObject:@"Family Golf"] && [vehicles containsObject:@"Self-test Polo"],
            vehicles);
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-all.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    LBClick(window, @"calendarAllVehicles");
    vehicles = [NSSet setWithArray:[calendar.entries valueForKey:NSStringFromSelector(@selector(vehicleTitle))]];
    LBCheck(@"and off: the chosen vehicle's only", !calendar.allVehicles && [vehicles isEqualToSet:[NSSet setWithObject:@"Family Golf"]],
            vehicles);
}

/* What the connect panel connected to, as its delegate. */
@interface LBConnected : NSObject <LBConnectPanelDelegate>
@property (nonatomic, strong) ODataSignIn *signIn;
@end

@implementation LBConnected
- (void)connectPanel:(LBConnectPanel *)panel didConnect:(ODataSignIn *)signIn {
    self.signIn = signIn;
}
@end

/* A server that asks no one, and an app that does not know its user: the
   panel asks who they are, refuses what is not an email, and connects as
   the one given, kept (for this run only, being a self-test). Signed out,
   the user is forgotten, and the panel shown again waits to be told to
   connect. */
static void LBConnectSteps(void) {
    /* Signed in through an identity provider (Tests/signed-in-check.sh):
       the user is the token's, by its email; a server that asks no one is
       not this one. */
    if ([[NSProcessInfo processInfo].environment[@"LB_SIGN_IN_TOKENS"] length]) {
        LBCheck(@"signed in through the identity provider, the user its token's email",
                LBAppStore.signIn.isSignedIn && [LBAppStore.user.email isEqualToString:LBAppStore.signIn.email ?: @"-"],
                [NSString stringWithFormat:@"%@ / %@", LBAppStore.user.email, LBAppStore.signIn.email]);
        return;
    }
    LBSetDefault(@"LBUser", @"");
    LBConnectPanel *panel = [[LBConnectPanel alloc] init];
    LBConnected *connected = [[LBConnected alloc] init];
    panel.delegate = connected;
    [panel showWithServer:LBRunRoot.absoluteString connecting:YES];
    for (int i = 0; i < 50 && [panel.emailField isHidden]; i++) LBSpin();
    LBCheck(@"connecting to a server that asks no one, with no user known: asked for an email",
            ![panel.emailField isHidden] && !connected.signIn, panel.statusLabel.stringValue);
    LBType(panel.window, @"emailField", @"just a name");
    LBClick(panel.window, @"connect");
    LBCheck(@"what is not an email refused", !connected.signIn && [panel.statusLabel.stringValue containsString:@"not an email"],
            panel.statusLabel.stringValue);
    LBType(panel.window, @"emailField", @"driver@example.org");
    LBClick(panel.window, @"connect");
    LBCheck(@"an email given: connected, as it", connected.signIn != nil
                && [[[NSUserDefaults standardUserDefaults] stringForKey:@"LBUser"] isEqualToString:@"driver@example.org"],
            [[NSUserDefaults standardUserDefaults] stringForKey:@"LBUser"]);
    [panel close];
    [LBConnectPanel signOut:connected.signIn];
    LBCheck(@"signed out of a server that asks no one: its user forgotten",
            ![[NSUserDefaults standardUserDefaults] stringForKey:@"LBUser"].length,
            [[NSUserDefaults standardUserDefaults] stringForKey:@"LBUser"]);
    LBConnectPanel *again = [[LBConnectPanel alloc] init];
    LBConnected *reconnected = [[LBConnected alloc] init];
    again.delegate = reconnected;
    [again showWithServer:nil connecting:NO];
    for (int i = 0; i < 20; i++) LBSpin();
    LBCheck(@"the panel after signing out: the server offered, waiting to be told to connect",
            !reconnected.signIn && [again.emailField isHidden] && again.serverField.stringValue.length && [again.connectButton isEnabled],
            again.statusLabel.stringValue);
    LBClick(again.window, @"connect");
    for (int i = 0; i < 50 && [again.emailField isHidden]; i++) LBSpin();
    LBCheck(@"told to connect: asked who the user is again", ![again.emailField isHidden] && !reconnected.signIn,
            again.statusLabel.stringValue);
    [again close];
    LBSetDefault(@"LBUser", @"self-test@example.org");
}

/* LB_STEPS=pictures, over a server Tests/sample-logbook.py filled (as
   Tests/pictures.sh runs it): the main window's tabs, the Family Golf
   chosen; the garage generator's page and its failure, the maintenance
   indicators; Go > Tasks, the Golf's work order to plan; Maintenance's
   pages, the asset picker and New Work Order's sheet. Each written where
   LB_SNAPSHOTS says. Nothing is changed. */
static void LBPictureSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    Vehicle *golf = nil;
    for (Vehicle *vehicle in controller.vehicles.arrangedObjects) {
        if ([vehicle.vehicleName isEqualToString:@"Family Golf"]) golf = vehicle;
    }
    LBCheck(@"the sample logbook's Family Golf", golf != nil, [controller.vehicles.arrangedObjects valueForKey:@"vehicleName"]);
    if (!golf) return;
    [controller.vehicles setSelectedObjects:@[ golf ]];
    [[LBWorkspace current] showNewVehicle];
    LBSpin();
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBSnapshot(window, @"vehicle");
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    for (Record *record in controller.records.arrangedObjects) {
        if ([record isKindOfClass:[Service class]] && [((Service *)record).workState isEqualToString:LBWorkDone])
            [controller.records setSelectedObjects:@[ record ]];
    }
    LBSpin();
    LBSnapshot(window, @"records");
    /* Each kind of record the sample has, its form in the inspector. */
    NSMutableSet *pictured = [NSMutableSet set];
    for (Record *record in controller.records.arrangedObjects) {
        NSString *kind = record.entity.name;
        if ([pictured containsObject:kind]) continue;
        [pictured addObject:kind];
        [controller.records setSelectedObjects:@[ record ]];
        LBSpin();
        LBSnapshot(window, [@"record-" stringByAppendingString:kind]);
    }
    [tabs selectTabViewItemWithIdentifier:@"reminders"];
    LBSpin();
    LBSnapshot(window, @"reminders");
    /* A reminder chosen, and its Reschedule… form in the inspector. */
    NSButton *reschedule = (NSButton *)LBControl(window.contentView, @"reschedule");
    if (reschedule.isEnabled) {
        [reschedule performClick:nil];
        LBSpin();
        LBSnapshot(window, @"reminder-reschedule");
    }
    [tabs selectTabViewItemWithIdentifier:@"calendar"];
    controller.calendarController.allVehicles = YES;
    LBSpin();
    LBSnapshot(window, @"calendar");
    [tabs selectTabViewItemWithIdentifier:@"reports"];
    LBSpin();
    LBShowReport(controller, @"Costs by Month");
    LBSnapshot(window, @"report-costs");
    LBShowReport(controller, @"Fuel");
    LBSnapshot(window, @"report-fuel");
    /* An asset that is no vehicle: its page, its failure chosen in its
       records; then every asset's indicators. */
    Asset *generator = nil;
    for (Asset *asset in controller.vehicles.arrangedObjects) {
        if ([asset.vehicleName isEqualToString:@"Garage generator"]) generator = asset;
    }
    LBCheck(@"the sample logbook's generator", generator != nil, [controller.vehicles.arrangedObjects valueForKey:@"vehicleName"]);
    if (!generator) return;
    [controller.vehicles setSelectedObjects:@[ generator ]];
    [[LBWorkspace current] showNewVehicle];
    LBSpin();
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBSnapshot(window, @"asset");
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    for (Record *record in controller.records.arrangedObjects) {
        if ([record isKindOfClass:[Failure class]]) [controller.records setSelectedObjects:@[ record ]];
    }
    LBSpin();
    LBSnapshot(window, @"asset-records");
    [tabs selectTabViewItemWithIdentifier:@"reports"];
    LBSpin();
    LBShowReport(controller, @"Maintenance");
    LBSnapshot(window, @"report-maintenance");
    /* Go > Tasks: the Golf's brakes, a work order to plan. */
    LBTasksWindowController *tasks = LBTasksWindow();
    NSWindow *shownIn = LBShown(tasks);
    for (int i = 0; i < 25 && !tasks.openTasks.count; i++) {
        LBClick(shownIn, @"refresh");
        LBSpin();
    }
    LBCheck(@"Tasks: the work order's Plan the work", [[tasks.openTasks valueForKey:@"name"] containsObject:@"Plan the work"],
            [tasks.openTasks valueForKey:@"name"]);
    if (tasks.openTasks.count) [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBSpin();
    LBSnapshot(shownIn, @"tasks");
    /* Maintenance: every asset; the work orders, the first chosen; the
       calendar of every asset. */
    LBWorkspace *workspace = [LBWorkspace current];
    [workspace showMaintenanceTab:@"assets"];
    LBSpin();
    LBMaintenanceController *maintenance = workspace.maintenance;
    if ([maintenance.assetsList.arrangedObjects count]) [maintenance.assetsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBSpin();
    LBSnapshot(window, @"assets");
    [workspace showMaintenanceTab:@"workOrders"];
    maintenance.workOrderState = 2;
    LBSpin();
    if ([maintenance.workOrdersList.arrangedObjects count]) [maintenance.workOrdersTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBSpin();
    LBSnapshot(window, @"work-orders");
    /* The Assets field's Choose…: the picker, two assets ticked; Cancel. */
    LBClick(window, @"workOrderAssetFilterChoose");
    LBPicker *picker = maintenance.assetPicker;
    LBCheck(@"the asset picker shown", picker != nil, nil);
    if (picker) {
        for (LBPickerRow *row in picker.rows) {
            if (row.object == golf || row.object == generator) row.chosen = YES;
        }
        [picker rowTicked:nil];
        LBSpin();
        LBSnapshot(picker.panel, @"asset-picker");
        LBClick(picker.panel, @"pickerCancel");
    }
    /* File > New Work Order…: its sheet, what it is for typed; dismissed. */
    LBMenuCommand(window, @selector(newWorkOrder:));
    LBSpin();
    LBCheck(@"New Work Order's sheet", window.attachedSheet == maintenance.workOrderPanel, window.attachedSheet);
    if (window.attachedSheet == maintenance.workOrderPanel) {
        LBType(maintenance.workOrderPanel, @"orderTitle", @"Coolant drips under the car");
        LBSpin();
        LBSnapshot(maintenance.workOrderPanel, @"new-work-order");
        [maintenance dismissWorkOrderPanel:nil];
        LBSpin();
    }
    [workspace showMaintenanceTab:@"preventive"];
    LBSpin();
    if ([maintenance.schedulesList.arrangedObjects count]) [maintenance.schedulesTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    LBSpin();
    LBSnapshot(window, @"preventive-maintenance");
    [workspace showMaintenanceTab:@"calendar"];
    LBSpin();
    LBSnapshot(window, @"maintenance-calendar");
    [workspace showMaintenanceTab:@"indicators"];
    for (int i = 0; i < 10; i++) LBSpin();
    LBSnapshot(window, @"indicators");
    /* The places: Locations, the garage chosen (the generator in it);
       Crews, the weekend crew chosen; the spring check's page. */
    LBMenuCommand(window, @selector(showLocations:));
    LBSpin();
    for (FunctionalLocation *place in maintenance.placeRows) {
        if ([place.placeName isEqualToString:@"Garage"]) [maintenance.placesList setSelectedObjects:@[ place ]];
    }
    LBSpin();
    LBSnapshot(window, @"locations");
    LBMenuCommand(window, @selector(showCrews:));
    LBSpin();
    if (maintenance.crewRows.count) [maintenance.crewsList setSelectedObjects:@[ maintenance.crewRows.firstObject ]];
    LBSpin();
    LBSnapshot(window, @"crews");
    NSFetchRequest *jobs = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Job class])];
    Job *spring = [[controller.context executeFetchRequest:jobs error:NULL] firstObject];
    LBCheck(@"the sample's job", spring != nil, nil);
    if (spring) {
        LBJobWindowController *jobPage = [[LBJobWindowController alloc] initWithStore:controller.store job:spring];
        jobPage.quiet = YES;
        [jobPage showWindow:nil];
        LBSpin();
        LBSnapshot(window, @"job");
        [jobPage close];
        LBSpin();
    }
    /* Stock: the items, the engine oil chosen; the spark plugs' card (its
       holdings, and its moves: in, sold, counted); the purchases, the one
       partly received chosen, then open; the counts; the overview. */
    [workspace showStockTab:@"items" ofCatalog:nil];
    LBSpin();
    LBStockWindowController *stock = workspace.stock;
    StockItem *oil = nil, *plugs = nil;
    for (StockItem *item in stock.itemList.arrangedObjects) {
        if ([item.itemName hasPrefix:@"Engine oil"]) oil = item;
        if ([item.itemName isEqualToString:@"Spark plug"]) plugs = item;
    }
    LBCheck(@"the sample's spare parts", oil && plugs, [stock.itemList.arrangedObjects valueForKey:@"itemName"]);
    if (!oil || !plugs) return;
    [stock.itemList setSelectedObjects:@[ oil ]];
    LBSpin();
    LBSnapshot(window, @"stock-items");
    [stock.itemList setSelectedObjects:@[ plugs ]];
    [stock openItem:nil];
    LBStockItemWindowController *card = LBOpened(stock, [LBStockItemWindowController class]);
    for (int i = 0; i < 5; i++) LBSpin();
    LBSnapshot(card.window, @"stock-item");
    [card close];
    [workspace showStockTab:@"purchaseOrders" ofCatalog:nil];
    LBSpin();
    PurchaseOrder *partly = nil;
    for (PurchaseOrder *order in stock.purchaseList.arrangedObjects) if (order.isPartlyReceived) partly = order;
    LBCheck(@"the sample's order partly received", partly != nil, [stock.purchaseList.arrangedObjects valueForKey:@"runningNumber"]);
    if (!partly) return;
    [stock.purchaseList setSelectedObjects:@[ partly ]];
    LBSpin();
    LBSnapshot(window, @"stock-purchases");
    [stock openPurchase:nil];
    LBStockOrderWindowController *purchase = LBOpened(stock, [LBStockOrderWindowController class]);
    for (int i = 0; i < 5; i++) LBSpin();
    LBSnapshot(purchase.window, @"stock-purchase");
    [purchase close];
    [workspace showStockTab:@"counts" ofCatalog:nil];
    LBSpin();
    if ([stock.countList.arrangedObjects count]) [stock.countList setSelectionIndex:0];
    LBSpin();
    LBSnapshot(window, @"stock-counts");
    [workspace showStockTab:@"overview" ofCatalog:nil];
    for (int i = 0; i < 5; i++) LBSpin();
    LBSnapshot(window, @"stock-overview");
}


/* An asset that is no vehicle, added in one go (New Asset…): a generator
   of a class typed, bought for a price from a shop, metered in hours; in
   the sidebar among the vehicles, its page without a vehicle's fields; the
   server has it, a unit of its product, bought. */
static void LBGeneratorSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    LBAddAsset(window, @{ @"newAssetName": @"Self-test Generator", @"newAssetKind": @"Generator", @"newAssetMake": @"Honda",
                          @"newAssetModel": @"EU22i", @"newAssetSerial": @"EAJJ-1234567", @"newAssetPrice": @"1099",
                          @"newAssetCurrency": @"EUR", @"newAssetSeller": @"Power Shop", @"newAssetMeter": @"h",
                          @"newAssetReading": @"12" });
    Asset *generator = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"a generator added, chosen: an asset, no vehicle; of the class Generator, made; in hours",
            [generator.vehicleName isEqualToString:@"Self-test Generator"] && !generator.lb_isVehicle
                && [generator.lb_kind isEqualToString:@"Generator"] && [generator.meterUnit.code isEqualToString:@"h"]
                && [generator.lb_serial isEqualToString:@"EAJJ-1234567"]
                && [generator.purchaseMileageQuantity compare:[NSDecimalNumber decimalNumberWithString:@"12"]] == NSOrderedSame,
            [NSString stringWithFormat:@"%@ %@ %@", generator.vehicleName, generator.lb_kind, generator.meterUnit.code]);
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    NSPopUpButton *kind = (NSPopUpButton *)LBControl(window.contentView, @"vehicleKind");
    LBCheck(@"its page: no Year, no Registration; its Kind its class, offering classes, not cars; its serial no VIN",
            LBControl(window.contentView, @"manufactureYear").isHidden && LBControl(window.contentView, @"registrationNumber").isHidden
                && [kind.titleOfSelectedItem isEqualToString:@"Generator"] && [kind indexOfItemWithTitle:@"Car"] < 0
                && [((NSTextField *)LBControl(window.contentView, @"vinLabel")).stringValue isEqualToString:@"Serial:"],
            [NSString stringWithFormat:@"%@ %@", kind.itemTitles, ((NSTextField *)LBControl(window.contentView, @"vinLabel")).stringValue]);
    /* Its meter, on its page: hours, among units of any dimension. */
    NSPopUpButton *meter = (NSPopUpButton *)LBControl(window.contentView, @"meterUnit");
    LBCheck(@"its page's Meter: h, offering cycles too", !meter.isHidden && [meter.titleOfSelectedItem isEqualToString:@"h"]
                && [meter indexOfItemWithTitle:@"cycles"] >= 0,
            meter.itemTitles);
    Asset *kept = (Asset *)LBVehicleNamed(@"Self-test Generator");
    LBCheck(@"the server has it: an asset of Honda's EU22i, bought from Power Shop for 1099 EUR",
            kept && ![kept isKindOfClass:[Vehicle class]] && [kept.lb_make isEqualToString:@"Honda"] && [kept.lb_model isEqualToString:@"EU22i"]
                && [kept.equipmentClass.name isEqualToString:@"Generator"] && [kept.purchasePriceAmount compare:[NSDecimalNumber decimalNumberWithString:@"1099"]] == NSOrderedSame,
            [NSString stringWithFormat:@"%@ %@ %@", kept, kept.equipmentClass.name, kept.purchasePriceAmount]);
    /* Cancelled: nothing made. */
    NSUInteger listed = [controller.vehicles.arrangedObjects count];
    NSWindow *sheet = LBOpenNewAsset(window);
    LBType(sheet, @"newAssetName", @"Never made");
    LBClick(sheet, @"dismissNewAsset");
    LBSpin();
    LBCheck(@"New Asset… cancelled: the sheet gone, nothing made", !window.attachedSheet && [controller.vehicles.arrangedObjects count] == listed
                && !controller.context.hasChanges,
            nil);

    /* Its unit, in its product's window: out of stock, in service, the
       Units tab says as what; double-clicked, its page shown. */
    StockItem *product = generator.stockUnit.stockItem;
    LBStockItemWindowController *card = [[LBStockItemWindowController alloc] initWithStore:LBAppStore item:product catalog:product.catalog];
    card.quiet = YES;
    [card showWindow:nil];
    LBSpin();
    [card.cardTabs selectTabViewItemWithIdentifier:@"units"];
    LBSpin();
    NSTableView *units = card.stockUnitsTable;
    NSString *where = units.numberOfRows == 1 ? LBColumnText(units, @"location", 0) : nil;
    LBCheck(@"its product's Units tab: its unit, Where: In service: Self-test Generator", [where isEqualToString:@"In service: Self-test Generator"],
            [NSString stringWithFormat:@"%ld rows, %@", (long)units.numberOfRows, where]);
    Asset *other = nil;
    for (Asset *asset in controller.vehicles.arrangedObjects) if (![asset.vehicleName isEqualToString:@"Self-test Generator"]) other = asset;
    if (other) controller.vehicles.selectedObjects = @[ other ];
    [[LBWorkspace current] showNewVehicle];
    LBSpin();
    LBCheck(@"another asset chosen, its page shown: nothing of either changed", !controller.context.hasChanges,
            LBChangesOf(controller.context));
    if (units.numberOfRows == 1) [units selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    [units sendAction:units.doubleAction to:units.target];
    LBSpin();
    Asset *shown = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"its unit double-clicked: the generator chosen, its page shown", [shown.vehicleName isEqualToString:@"Self-test Generator"]
                && ![LBWorkspace current].shownScreen,
            [NSString stringWithFormat:@"%@ %@", shown.vehicleName, [LBWorkspace current].shownScreen]);
    LBCheck(@"double-clicked: nothing changed", !controller.context.hasChanges, LBChangesOf(controller.context));
    [card close];
    LBSpin();
    LBCheck(@"the product's window closed: nothing changed", !controller.context.hasChanges, LBChangesOf(controller.context));
}

/* Every object of the context read again (FreeCoreData has no
   -refreshAllObjects). */
static void LBRefreshAll(NSManagedObjectContext *context) {
    for (NSManagedObject *object in [context.registeredObjects allObjects]) [context refreshObject:object mergeChanges:NO];
}

/* The sidebar's row of that title, its index; -1 for none. */
static NSInteger LBSidebarRow(NSString *title) {
    NSOutlineView *sidebar = [LBWorkspace current].sidebar;
    for (NSInteger r = 0; r < sidebar.numberOfRows; r++) {
        if ([[[sidebar itemAtRow:r] valueForKey:@"title"] isEqual:title]) return r;
    }
    return -1;
}

/* The migration's review (Review.xib), as a store migrated from before
   assets leaves it: the user to review it, the generator's product with
   two plan tasks of its oil, said to conflict. Under Work in the sidebar;
   the generator's two schedules listed with the conflict; one taken off
   the plan, its plan task gone at the server and the other's conflict no
   longer said; an open reminder shown in Reminders; Done Reviewing: gone
   from the sidebar, the user no longer to review it at the server. */
static void LBReviewSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    LBWorkspace *workspace = [LBWorkspace current];
    NSManagedObjectContext *server = LBServerContext();
    /* What the server has now, not what this context read before the
       generator was made (its location's holdings). */
    LBRefreshAll(server);
    User *there = [LBServerObjects([User class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(email)),
                                                                              controller.store.user.email]) firstObject];
    Asset *generator = (Asset *)LBVehicleNamed(@"Self-test Generator");
    StockItem *product = generator.stockUnit.stockItem;
    PlanTask *often = nil, *seldom = nil;
    for (NSString *hours in @[ @"50", @"100" ]) {
        PlanTask *plan = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([PlanTask class]) inManagedObjectContext:server];
        plan.id = [NSUUID UUID];
        plan.stockItem = product;
        plan.task = @"Oil change";
        plan.intervalQuantity = [NSDecimalNumber decimalNumberWithString:hours];
        plan.intervalDistanceUnit = generator.meterUnit;
        plan.note = @"From the logbook before plans: at other intervals. Review the plan.";
        if ([hours isEqual:@"50"]) often = plan;
        else seldom = plan;
    }
    there.isToReviewTheMigration = YES;
    NSError *error = nil;
    LBCheck(@"as a migration leaves it: the generator's product's oil every 50 h and every 100 h, said to conflict; to review",
            there && product && LBServerSaved(&error)
                && [LBServerObjects([Schedule class], [NSPredicate predicateWithFormat:@"planTask == %@", often]) count] == 1
                && [LBServerObjects([Schedule class], [NSPredicate predicateWithFormat:@"planTask == %@", seldom]) count] == 1,
            error);
    [controller readAgain];
    [workspace reloadSidebar];
    LBSpin();
    NSInteger row = LBSidebarRow(@"Review the Update");
    LBCheck(@"the sidebar's Review the Update, under Work", row >= 0 && controller.store.user.isToReviewTheMigration, nil);
    if (row < 0) return;
    [workspace.sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    LBSpin();
    LBReviewController *review = workspace.review;
    NSPredicate *ofGenerator = [NSPredicate predicateWithFormat:@"vehicle.vehicleName == 'Self-test Generator'"];
    NSArray *listed = [review.plannedSchedules filteredArrayUsingPredicate:ofGenerator];
    LBCheck(@"shown (Review.xib loaded, connected): the generator's two schedules, its product, the conflict said",
            workspace.shownScreen == review && review.schedulesTable && review.remindersTable && listed.count == 2
                && [[listed.firstObject valueForKeyPath:@"planTask.note"] hasPrefix:@"From the logbook"]
                && [[listed.firstObject valueForKeyPath:@"planTask.stockItem.lbTitle"] containsString:@"EU22i"],
            [listed valueForKey:@"lbEvery"]);
    /* LB_SCREENSHOT=file.png: the review, beside it (macOS). */
    if (getenv("LB_SCREENSHOT")) {
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-review.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    Schedule *own = nil;
    for (Schedule *schedule in listed) {
        if ([schedule.intervalQuantity compare:[NSDecimalNumber decimalNumberWithString:@"50"]] == NSOrderedSame) own = schedule;
    }
    review.schedules.selectedObjects = own ? @[ own ] : @[];
    LBSpin();
    LBCheck(@"one chosen: Take Off the Plan enabled", ((NSButton *)LBControl(window.contentView, @"takeOffPlan")).isEnabled, nil);
    LBClick(window, @"takeOffPlan");
    LBRefreshAll(LBServerContext());
    NSArray *left = [LBServerObjects([PlanTask class], [NSPredicate predicateWithFormat:@"stockItem == %@", product]) copy];
    Schedule *keptOwn = [LBServerObjects([Schedule class], [NSPredicate predicateWithFormat:@"id == %@", own.id]) firstObject];
    LBCheck(@"taken off: the generator's own at the server, its plan task gone, the other no longer said to conflict; one row left",
            keptOwn && !keptOwn.planTask && left.count == 1 && ![left.firstObject note] && !keptOwn.endedOn
                && [review.plannedSchedules filteredArrayUsingPredicate:ofGenerator].count == 1,
            [NSString stringWithFormat:@"%@ %lu %@", keptOwn.planTask, (unsigned long)left.count, [left.firstObject note]]);

    Reminder *open = [review.openReminders filteredArrayUsingPredicate:ofGenerator].firstObject;
    LBCheck(@"the generator's open reminders listed", open != nil, review.openReminders);
    review.reminders.selectedObjects = open ? @[ open ] : @[];
    LBSpin();
    LBClick(window, @"showReminder");
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    LBCheck(@"Show in Reminders: the generator's Reminders tab, the reminder chosen", workspace.shownScreen == nil
                && [tabs.selectedTabViewItem.identifier isEqual:@"reminders"]
                && [controller.remindersController.reminders.selectedObjects containsObject:open],
            tabs.selectedTabViewItem.identifier);

    row = LBSidebarRow(@"Review the Update");
    if (row >= 0) [workspace.sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    LBSpin();
    LBClick(window, @"doneReviewing");
    /* Asked of the server again (the app's changes synced first). */
    there = [LBServerObjects([User class], [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(email)),
                                                                     controller.store.user.email]) firstObject];
    LBCheck(@"Done Reviewing: gone from the sidebar, the user no longer to review it, at the server", LBSidebarRow(@"Review the Update") < 0
                && !controller.store.user.isToReviewTheMigration && !there.isToReviewTheMigration && workspace.shownScreen != review,
            ([NSString stringWithFormat:@"row %ld, here %d, there %d, shown %@, error %@", (long)LBSidebarRow(@"Review the Update"),
                                        controller.store.user.isToReviewTheMigration, there.isToReviewTheMigration, workspace.shownScreen,
                                        controller.lastError]));
}

/* The logbook's steps: a vehicle added, and everything done with it. */
static Vehicle *LBAddingSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSUInteger before = [controller.vehicles.arrangedObjects count];
    NSArrayController *vehicles = controller.vehicles;
    LBCheck(@"the assets' controller is in entity mode, over the context", [vehicles.entityName isEqualToString:@"Asset"]
                                                                                 && vehicles.managedObjectContext == controller.context,
            [NSString stringWithFormat:@"%@ %@ canAdd %d", vehicles.entityName, vehicles.managedObjectContext, vehicles.canAdd]);

    /* New Asset…: a car, its make and model said, no year: refused, the
       sheet kept, saying why; its year and fuel said: added. */
    NSWindow *sheet = LBOpenNewAsset(window);
    LBNewAssetSheet *asked = [LBWorkspace current].assetSheet;
    LBCheck(@"its Kind a car until said otherwise, its meter in the user's unit, acquired today",
            [asked.kind isEqualToString:@"Car"] && asked.meter.length && asked.acquiredOn
                && [asked.kinds containsObject:@"Bicycle"] && [asked.meters containsObject:@"h"] && [asked.meters containsObject:@"None"],
            asked.kinds);
    LBType(sheet, @"newAssetName", @"Family Golf");
    LBType(sheet, @"newAssetMake", @"Volkswagen");
    LBType(sheet, @"newAssetModel", @"Golf VII");
    LBClick(sheet, @"addNewAsset");
    LBSpin();
    LBCheck(@"a car of no year nor fuel: refused, the sheet still there, saying why", window.attachedSheet == sheet
                && asked.problem.length && [controller.vehicles.arrangedObjects count] == before && !controller.context.hasChanges,
            asked.problem);
    LBType(sheet, @"newAssetYear", @"2016");
    LBType(sheet, @"newAssetFuel", @"Petrol");
    LBClick(sheet, @"addNewAsset");
    LBSpin();
    LBCheck(@"given its year and fuel: added, saved", !window.attachedSheet && !controller.context.hasChanges, asked.problem);
    LBCheck(@"a new vehicle, chosen", [controller.vehicles.arrangedObjects count] == before + 1
                                          && controller.vehicles.selectedObjects.count == 1,
            [NSString stringWithFormat:@"%lu listed (%lu before), %lu chosen", (unsigned long)[controller.vehicles.arrangedObjects count],
                                       (unsigned long)before, (unsigned long)controller.vehicles.selectedObjects.count]);
    Vehicle *added = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"as said in the sheet: a car, its name, make, model, year and fuel", [added.vehicleName isEqualToString:@"Family Golf"]
                && [added.lb_make isEqualToString:@"Volkswagen"] && [added.lb_model isEqualToString:@"Golf VII"]
                && added.manufactureYear == 2016 && [added.fuel isEqualToString:@"Petrol"] && [added.lb_kind isEqualToString:@"Car"],
            added.vehicleName);
    /* Its year and fuel cleared: the rules it breaks at those fields, as
       XFormsKit shows a constraint (LBFieldIssues). */
    [(NSTabView *)LBControl(window.contentView, @"tabs") selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    NSView *year = LBControl(window.contentView, @"manufactureYear");
    NSTextField *yearLabel = [controller.fieldIssues labelOf:year];
    NSView *below = nil;
    BOOL flipped = year.superview.isFlipped;
    for (NSView *each in year.superview.subviews) {
        if (![each isKindOfClass:[NSControl class]] || each.isHidden) continue;
        BOOL under = flipped ? NSMinY(each.frame) > NSMaxY(year.frame) : NSMaxY(each.frame) < NSMinY(year.frame);
        if (under && (!below || (flipped ? NSMinY(each.frame) < NSMinY(below.frame) : NSMaxY(each.frame) > NSMaxY(below.frame)))) below = each;
    }
    NSRect belowWas = below.frame;
    LBType(window, @"manufactureYear", @"");
    LBType(window, @"fuel", @"");
    [controller.fieldIssues refresh];
    NSArray *said = controller.fieldIssues.issues[@"Vehicle.manufactureYear"];
    NSView *yearRequired = [controller.fieldIssues requiredMarkOf:year];
    LBCheck(@"a car of no year: a ✱ before Year:, the label red, the rule in the model's words in red under the field, over nothing, the rows below moved down",
            [yearLabel.stringValue isEqualToString:@"Year:"] && yearRequired && NSMaxX(yearRequired.frame) <= NSMaxX(yearLabel.frame)
                && [LBSaidAt(controller.fieldIssues, year) isEqualToString:@"A car or a motorcycle was built in a year."] && LBProblemReadable(controller.fieldIssues, year)
                && said.count && controller.fieldIssues.issues[@"Vehicle.fuel"] && below && !NSEqualRects(below.frame, belowWas),
            [NSString stringWithFormat:@"label %@, ✱ %@, said %@, line %@, below %@, issues %@", yearLabel.stringValue, yearRequired,
                                       LBSaidAt(controller.fieldIssues, year), NSStringFromRect([controller.fieldIssues problemOf:year].frame),
                                       NSStringFromRect(below.frame), controller.fieldIssues.issues]);
    LBType(window, @"manufactureYear", @"2016");
    LBType(window, @"fuel", @"Petrol");
    [controller.fieldIssues refresh];
    LBCheck(@"given a year and a fuel: nothing said, the label as it was, the rows back where they were",
            ![controller.fieldIssues problemOf:year] && [yearLabel.stringValue isEqualToString:@"Year:"] && NSEqualRects(below.frame, belowWas)
                && !controller.fieldIssues.issues[@"Vehicle.manufactureYear"] && !controller.fieldIssues.issues[@"Vehicle.fuel"],
            [NSString stringWithFormat:@"label %@, below %@ was %@, issues %@", yearLabel.stringValue, NSStringFromRect(below.frame),
                                       NSStringFromRect(belowWas), controller.fieldIssues.issues]);
    Vehicle *chosen = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"what was typed is the vehicle's", [chosen.vehicleName isEqualToString:@"Family Golf"] && chosen.manufactureYear == 2016,
            chosen.vehicleName);
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"saved", !controller.store.context.hasChanges && !controller.lastError,
            [NSString stringWithFormat:@"%@ / %@ / %@", controller.lastError, controller.store.context.updatedObjects,
                                       controller.store.context.insertedObjects]);
    Vehicle *kept = LBVehicleNamed(@"Family Golf");
    LBCheck(@"the server has it", [kept.lb_make isEqualToString:@"Volkswagen"] && [kept.lb_model isEqualToString:@"Golf VII"], kept);
    LBCheck(@"its owner the user", [kept.owner.email isEqualToString:controller.store.user.email], kept.owner.email);
    return kept;
}

/* A work order (Model/MaintenanceOrder.bpmn) on the vehicle: saved as a
   draft, its Plan the work task opened from Go > Tasks in the work order's
   window, planned in its sheet as a user does and submitted; then Do the
   work, done at a reading, submitted; closed by its process. */
static void LBWorkOrderSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSManagedObjectContext *context = controller.context;
    /* The window's own vehicle: kept is the server's. */
    NSFetchRequest *mine = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Vehicle class])];
    mine.predicate = [NSPredicate predicateWithFormat:@"id == %@", kept.id];
    Vehicle *vehicle = [[context executeFetchRequest:mine error:NULL] firstObject];
    LBCheck(@"the vehicle, in the window's context", vehicle != nil, kept.id);
    if (!vehicle) return;
    Service *order = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Service class]) inManagedObjectContext:context];
    order.id = [NSUUID UUID];
    order.vehicle = vehicle;
    order.enteredBy = controller.store.user;
    order.currency = @"EUR";
    order.workState = LBWorkDraft;
    order.title = @"Brakes squeal";
    order.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:context];
    LBCheck(@"a work order saved as a draft", [controller saveChanges], controller.lastError);
    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = LBTasksOf(tasks, order, @[ @"Plan the work" ]);
    LBCheck(@"its maintenance order started: Plan the work, the owner's", [names isEqualToArray:@[ @"Plan the work" ]],
            tasks.messageLabel.stringValue ?: names);
    LBWorkOrderWindowController * (^open)(void) = ^LBWorkOrderWindowController *(void) {
        for (NSUInteger i = 0; i < tasks.openTasks.count; i++) {
            if (![tasks.openTasks[i].businessKey isEqualToString:order.id.UUIDString]) continue;
            LBShown(tasks);
            [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
            LBClick(LBShown(tasks), @"open");
            LBWorkOrderWindowController *window = (LBWorkOrderWindowController *)tasks.stepWindow;
            window.quiet = YES;
            return [window isKindOfClass:[LBWorkOrderWindowController class]] ? window : nil;
        }
        return nil;
    };
    LBWorkOrderWindowController *planning = open();
    LBCheck(@"opened in the work order's window, Plan's sheet at once: PlanWorkOrder", planning
                && planning.window.attachedSheet == planning.planPanel && [planning.planForm.session.form.name isEqualToString:@"PlanWorkOrder"],
            planning.lastError ?: planning.planForm);
    if (!planning) return;
    [planning.planForm setValue:LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], nil) forKey:@"plannedDate"];
    LBChoose(planning.planPanel, @"planAssignee", controller.store.user.lbTitle);
    LBChoose(planning.planPanel, @"planState", @"Planned");
    LBClick(planning.planPanel, @"submitPlan");
    Service *there = LBServerOf(order);
    LBCheck(@"planned: the server's, assigned to the user; the sheet gone", [there.workState isEqualToString:@"Planned"] && there.plannedDate
                && [there.assignee.email isEqualToString:controller.store.user.email] && !planning.window.attachedSheet,
            planning.lastError ?: there.workState);
    [planning close];
    names = LBTasksOf(tasks, order, @[ @"Do the work" ]);
    LBCheck(@"then Do the work", [names isEqualToArray:@[ @"Do the work" ]], names);
    LBWorkOrderWindowController *doing = open();
    LBCheck(@"Do's sheet at once: DoWorkOrder", doing && doing.window.attachedSheet == doing.doPanel
                && [doing.doForm.session.form.name isEqualToString:@"DoWorkOrder"],
            doing.lastError ?: doing.doForm);
    if (!doing) return;
    [doing.doForm setValue:[NSDate dateWithTimeIntervalSinceNow:-60] forKey:@"timestamp"];
    LBType(doing.doPanel, @"doMileageValue", @"30000");
    LBType(doing.doPanel, @"doMileageUnit", @"km");
    LBChoose(doing.doPanel, @"doDriver", controller.store.user.lbTitle);
    LBChoose(doing.doPanel, @"doState", @"Done");
    LBClick(doing.doPanel, @"addWorkItem");
    LBTypeInCell(doing.doPanel, @"workItemsTable", 0, @"Brake pads");
    LBTypeInCell(doing.doPanel, @"workItemsTable", 1, @"85");
    NSTableView *itemsTable = (NSTableView *)LBControl(doing.doPanel.contentView, @"workItemsTable");
    NSTableColumn *currencyColumn = [itemsTable tableColumnWithIdentifier:@"costCurrency"];
    NSString *shownCurrency = [[itemsTable preparedCellAtColumn:[itemsTable columnWithIdentifier:@"costCurrency"] row:0] stringValue];
    LBCheck(@"the task's Currency column: the order's currency, filled in as its cost is typed",
            [currencyColumn.headerCell.stringValue isEqualToString:@"Currency"] && [shownCurrency isEqualToString:order.currency],
            [NSString stringWithFormat:@"%@ %@", currencyColumn.headerCell.stringValue, shownCurrency]);
    LBClick(doing.doPanel, @"submitDo");
    names = LBTasksOf(tasks, order, @[]);
    there = LBServerOf(order);
    for (int i = 0; i < 50 && ![there.workState isEqualToString:@"Closed"]; i++) {
        LBSpin();
        there = LBServerOf(order);
    }
    ServiceItem *pads = there.serviceItems.anyObject;
    LBCheck(@"done at 30000 km, its task Brake pads at 85 in the order's currency (none typed): no task left, the order closed by its process",
            names.count == 0 && [there.workState isEqualToString:@"Closed"] && LBIs(there.mileageQuantity, @"30000")
                && [pads.task isEqualToString:@"Brake pads"] && LBIs(pads.costAmount, @"85") && pads.costCurrency.length
                && [pads.costCurrency isEqualToString:there.currency],
            doing.lastError ?: [NSString stringWithFormat:@"%@ %@ %@ %@ %@ %@ (order in %@)", names, there.workState, there.mileageQuantity,
                                                          pads.task, pads.costAmount, pads.costCurrency, there.currency]);
    [doing close];
}

/* File > Import…: the menu's item, its summary's view (ImportSummary.xib)
   loaded and connected, and an export of Drivvo's into a vehicle of its
   own, as the menu does it without its panels: made, on the server, and
   imported again, nothing made. */
static void LBImportSteps(LBMainWindowController *controller) {
    NSMenuItem *file = [NSApp.mainMenu itemWithTitle:@"File"];
    NSMenuItem *item = [file.submenu itemWithTitle:@"Import…"];
    LBCheck(@"File > Import…, its action the window's import", item && [NSStringFromSelector(item.action) isEqualToString:@"importRecords:"],
            item ? NSStringFromSelector(item.action) : [file.submenu.itemArray valueForKey:@"title"]);
    NSArray *objects = nil;
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"ImportSummary" bundle:[NSBundle bundleForClass:[LBMainWindowController class]]];
    BOOL loaded = [nib instantiateWithOwner:controller topLevelObjects:&objects];
    LBCheck(@"ImportSummary.xib loaded: its view and its list connected, the list in the view; a new vehicle's make and year fields",
            loaded && controller.importSummaryView && controller.importSummaryText && controller.importCatalogField
                && [controller.importSummaryText isDescendantOf:controller.importSummaryView] && !controller.importSummaryText.isEditable
                && [controller.importMakeField isDescendantOf:controller.importSummaryView]
                && [controller.importYearField isDescendantOf:controller.importSummaryView] && controller.importMakeField.isEditable,
            [NSString stringWithFormat:@"%d %@ %@", loaded, controller.importSummaryView, controller.importSummaryText]);
    controller.importSummaryView = nil;
    controller.importSummaryText = nil;
    controller.importCatalogField = nil;
    controller.importMakeField = nil;
    controller.importYearField = nil;

    Vehicle *damas = LBMakeAsset([Vehicle class], controller.store.user, @"Daewoo", @"Damas", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    damas.id = [NSUUID UUID];
    damas.vehicleName = @"Self-test Damas";
    damas.manufactureYear = 2010;
    damas.fuel = @"Petrol";
    LBCheck(@"a vehicle to import into, saved", [controller saveChanges], controller.lastError);
    NSString *export = @"##Vehicle\n\"Name\",\"Model\",\"License plate\",\"Fuel capacity(L)\",\"Year\",\"Notes\",\"Purchase price\",\"Sale price\"\n"
                       @"\"\",\"Damas\",\"\",\"37.00\",\"0\",\"\",\"0.0\",\"0.0\"\n\n"
                       @"##Refuelling\n\"Odometer (km)\",\"Date\",\"Fuel\",\"Price / L\",\"Total cost\",\"Volume\",\"Filled tank completely\","
                       @"\"Petrol station\",\"Driver\",\"Payment method\",\"Reason\",\"Notes\",\"Discount\"\n"
                       @"\"1200\",\"2025-05-02 10:34:47\",\"Gasoline\",\"2.00\",\"44.00\",\"22.00\",\"Yes\",\"Petrol Asia\",\"\",\"\",\"\",\"\",\"0.0\"\n"
                       @"\"1000\",\"2025-04-29 04:47:18\",\"Gasoline\",\"2.00\",\"30.00\",\"15.00\",\"Yes\",\"Royal Petrol\",\"\",\"\",\"\",\"\",\"0.0\"\n\n"
                       @"##Service\n\"Odometer (km)\",\"Date\",\"Total cost\",\"Type of service\",\"Service location\",\"Driver\",\"Payment method\","
                       @"\"Notes\",\"Title\",\"Discount\",\"Instalments\",\"First instalment\"\n"
                       @"\"1300\",\"2025-05-19 14:50:47\",\"30.00\",\"Fuel Filter\",\"\",\"\",\"Money\",\"Labour only.\",\"\",\"0.0\",\"\",\"\"\n";
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"lb-self-test-drivvo.csv"]];
    [export writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSUInteger made = 0, skipped = 0;
    NSError *error = nil;
    BOOL done = [controller importFile:url intoVehicle:damas made:&made skipped:&skipped error:&error];
    LBCheck(@"Drivvo's export imported: 3 made", done && made == 3 && skipped == 0,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)made, (unsigned long)skipped]);
    if (LBAppStore.local) [LBAppStore syncAndWait:NULL];
    Vehicle *there = LBVehicleNamed(@"Self-test Damas");
    NSUInteger fills = 0, services = 0;
    for (Record *record in there.records) {
        [record.managedObjectContext refreshObject:record mergeChanges:NO];
        if ([record isKindOfClass:[FillUp class]]) fills++;
        if ([record isKindOfClass:[Service class]]) services++;
    }
    LBCheck(@"the server has them: two fill-ups, the service at no garage", fills == 2 && services == 1,
            [NSString stringWithFormat:@"%lu fill-ups, %lu services; issues %@", (unsigned long)fills, (unsigned long)services,
                                       [LBAppStore.local.issues valueForKey:@"message"]]);
    done = [controller importFile:url intoVehicle:damas made:&made skipped:&skipped error:&error];
    LBCheck(@"imported again: nothing made, 3 there", done && made == 0 && skipped == 3,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)made, (unsigned long)skipped]);
    [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
}

/* A bicycle, as a user adds one: its kind chosen, no fuel or year said,
   saved; no meter, a ride's readings worked out from its length. A chain
   in stock fitted to it from the component change's tab: out of stock,
   its wear the ride's. A fill-up of it refused in the model's words. */
static void LBBicycleSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSTabView *tabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBAddAsset(window, @{ @"newAssetName": @"Self-test Bicycle", @"newAssetKind": @"Bicycle", @"newAssetMake": @"Surly",
                          @"newAssetModel": @"Long Haul Trucker" });
    Vehicle *bike = controller.vehicles.selectedObjects.firstObject;
    LBCheck(@"its Kind said: a bicycle", [bike.lb_kind isEqualToString:@"Bicycle"], bike.lb_kind);
    LBCheck(@"a bicycle saved with no fuel and no year", !controller.store.context.hasChanges && !bike.fuel && !bike.manufactureYear,
            [LBWorkspace current].assetSheet.problem);
    Vehicle *kept = LBVehicleNamed(@"Self-test Bicycle");
    LBCheck(@"the server has it, a bicycle", [kept.lb_kind isEqualToString:@"Bicycle"] && !kept.fuel, kept.lb_kind);

    /* No meter: its readings its trips' lengths, added up. */
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    NSButton *noMeter = (NSButton *)LBControl(window.contentView, @"vehicleHasNoMeter");
    LBCheck(@"its No meter box", noMeter != nil, nil);
    NSPopUpButton *meter = (NSPopUpButton *)LBControl(window.contentView, @"meterUnit");
    LBCheck(@"a vehicle's Meter offers distances alone", !meter.isHidden && [meter indexOfItemWithTitle:@"km"] >= 0
                && [meter indexOfItemWithTitle:@"h"] < 0,
            meter.itemTitles);
    [controller.fieldIssues refresh];
    /* The ✱ marks drawn on a row: at most one, and none for the No
       meter box (a checkbox always has a value) or the label of Meter. */
    NSMutableArray *onMeterRow = [NSMutableArray array], *onBoxRow = [NSMutableArray array];
    for (NSView *each in meter.superview.subviews) {
        if (each.isHidden || ![NSStringFromClass([each class]) isEqualToString:@"LBRequiredMark"]) continue;
        if (fabs(NSMidY(each.frame) - NSMidY(meter.frame)) <= 8)
            [onMeterRow addObject:NSMinX(each.frame) < NSMinX(LBControl(window.contentView, @"meterLabel").frame) ? @"(left of the label)"
                                                                                                                : each.toolTip ?: @""];
        if (fabs(NSMidY(each.frame) - NSMidY(noMeter.frame)) <= 8) [onBoxRow addObject:each.toolTip ?: @""];
    }
    LBCheck(@"no ✱ twice on the Meter row, no ✱ for the No meter box",
            [NSSet setWithArray:onMeterRow].count == onMeterRow.count && ![onMeterRow containsObject:@"(left of the label)"] && ![onBoxRow containsObject:@"Required"],
            [NSString stringWithFormat:@"Meter row %@, box row %@", onMeterRow, onBoxRow]);
    [noMeter performClick:nil];
    LBSpin();
    LBCheck(@"ticked: the bicycle has no meter; its Meter gone", bike.hasNoMeter && meter.isHidden, nil);
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    Trip *ride = (Trip *)LBAddRecord(controller, [Trip class]);
    ride.timestamp = [NSDate dateWithTimeIntervalSinceNow:-7200];
    ride.moment = [NSDate dateWithTimeIntervalSinceNow:-5400];
    LBType(window, @"TripLengthValue", @"12");
    Trip *keptRide = LBSaved(controller, ride, @"a ride of 12 km saved");
    LBCheck(@"its readings worked out: from 0 to 12", LBIs(ride.mileageQuantity, @"0") && LBIs(ride.distanceQuantity, @"12")
                && LBIs(keptRide.distanceQuantity, @"12"),
            [NSString stringWithFormat:@"%@-%@", ride.mileageQuantity, ride.distanceQuantity]);

    /* A chain in stock (a unit of an item of a catalog's), fitted from its
       tab: out of stock, wearing with the bicycle. */
    NSManagedObjectContext *context = controller.context;
    Catalog *parts = [Catalog lb_newCatalogNamed:@"Self-test parts" owner:controller.store.user inContext:context];
    Category *chains = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Category class]) inManagedObjectContext:context];
    chains.id = [NSUUID UUID];
    chains.categoryName = @"Chain";
    chains.catalog = parts;
    StockItem *kmc = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([StockItem class]) inManagedObjectContext:context];
    kmc.id = [NSUUID UUID];
    kmc.itemName = @"KMC X9";
    kmc.catalog = parts;
    kmc.category = chains;
    kmc.created = [NSDate date];
    kmc.sku = [parts lb_nextSKU];
    StockUnit *chain = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([StockUnit class]) inManagedObjectContext:context];
    chain.id = [NSUUID UUID];
    chain.stockItem = kmc;
    /* A warehouse of its own name: the stock steps choose Main / Default. */
    parts.warehouses.anyObject.warehouseName = @"Self-test bench";
    Location *shelf = parts.warehouses.anyObject.locations.anyObject;
    Move *found = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Move class]) inManagedObjectContext:context];
    found.id = [NSUUID UUID];
    found.stockItem = kmc;
    found.stockUnit = chain;
    found.moved = [NSDecimalNumber one];
    found.destination = shelf;
    found.adjustmentReason = @"Found";
    found.moment = [NSDate dateWithTimeIntervalSinceNow:-9000];
    found.user = controller.store.user;
    [shelf lb_holdingOf:kmc];
    LBCheck(@"a chain in stock, a unit of KMC X9: saved", [controller saveChanges] && chain.location == shelf, controller.lastError ?: chain.location);
    ComponentChange *fit = (ComponentChange *)LBAddRecord(controller, [ComponentChange class]);
    fit.timestamp = [NSDate dateWithTimeIntervalSinceNow:-8000];
    LBChoose(window, @"ComponentChangeUnit", @"KMC X9");
    LBType(window, @"ComponentChangePosition", @"Rear");
    ComponentChange *keptFit = LBSaved(controller, fit, @"the component change saved");
    LBCheck(@"the server has it: the chain fitted, at the rear, at 0 (before the ride)", [keptFit.stockUnit.id isEqual:chain.id]
                && [keptFit.mountPosition isEqualToString:@"Rear"] && LBIs(fit.mileageQuantity, @"0"),
            [NSString stringWithFormat:@"%@ %@ %@", keptFit.stockUnit.id, keptFit.mountPosition, fit.mileageQuantity]);
    LBCheck(@"fitted from stock: moved out of it, Fitted", chain.location == nil && fit.moves.count == 1
                && [fit.moves.anyObject.adjustmentReason isEqualToString:@"Fitted"],
            chain.location.locationName ?: @(fit.moves.count));
    LBChooseRecord(controller, fit);
    LBCheck(@"its wear said: 12 km so far, fitted", [controller.componentWear hasPrefix:@"12 "] && [controller.componentWear hasSuffix:@"so far, fitted"],
            controller.componentWear);

    /* A lamp, an asset of its own (no vehicle, no meter), fitted from the
       same tab: one of the bicycle's components, on its page. */
    NSError *made = nil;
    Asset *lamp = LBMakeNewAsset([Asset class], controller.store.user, @"Self-test lamp", [NSDate dateWithTimeIntervalSinceNow:-86400], &made);
    lamp.vehicleName = @"Self-test lamp";
    lamp.lb_hasNoMeter = YES;
    LBCheck(@"a lamp, an asset with no meter: saved", lamp && [controller saveChanges], made ?: controller.lastError);
    ComponentChange *lampOn = (ComponentChange *)LBAddRecord(controller, [ComponentChange class]);
    lampOn.timestamp = [NSDate dateWithTimeIntervalSinceNow:-7000];
    LBChoose(window, @"ComponentChangeUnit", @"Self-test lamp");
    LBSaved(controller, lampOn, @"the lamp's change saved");
    LBCheck(@"the lamp fitted in the bicycle, here and on the server", lamp.parent == bike
                && [LBVehicleNamed(@"Self-test Bicycle").lb_components isEqualToString:@"Self-test lamp"],
            [NSString stringWithFormat:@"%@; there %@", lamp.parent.vehicleName, LBVehicleNamed(@"Self-test Bicycle").lb_components]);
    /* A failure of the lamp while it is on: the bicycle's too (Record
       concerns Asset), in its logbook, said whose; gone again after. */
    Failure *flicker = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Failure class]) inManagedObjectContext:context];
    flicker.id = [NSUUID UUID];
    flicker.vehicle = lamp;
    flicker.timestamp = [NSDate dateWithTimeIntervalSinceNow:-6900];
    flicker.enteredBy = controller.store.user;
    flicker.driver = controller.store.user;
    flicker.failureMode = @"Flickers";
    flicker.failureImpact = @"Incipient";
    BOOL flickered = [controller saveChanges];
    NSDictionary *lampRow = nil;
    for (NSDictionary *row in [[[LBReportData alloc] initWithContext:controller.context] recordsOfVehicle:bike from:nil to:nil]) {
        if ([row[@"Kind"] isEqual:@"Failure"] && [row[@"Note"] isEqual:@"Self-test lamp"]) lampRow = row;
    }
    LBCheck(@"the lamp's failure, in the bicycle's logbook, said whose", flickered && lampRow
                && [flicker.lb_concerns isEqualToArray:@[ lamp, bike ]],
            controller.lastError ?: [flicker.lb_concerns valueForKey:@"vehicleName"]);
    [context deleteObject:flicker];
    LBCheck(@"and gone again", [controller saveChanges], controller.lastError);
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    NSTextField *components = (NSTextField *)LBControl(window.contentView, @"components");
    NSTextField *fittedIn = (NSTextField *)LBControl(window.contentView, @"fittedIn");
    LBCheck(@"its page: Components the lamp, Fitted in none (—)", [components.stringValue isEqualToString:@"Self-test lamp"]
                && !fittedIn.stringValue.length && [fittedIn.placeholderString isEqualToString:@"—"] && !components.isEditable
                && !fittedIn.isEditable,
            [NSString stringWithFormat:@"%@ / %@ (%@)", components.stringValue, fittedIn.stringValue, fittedIn.placeholderString]);
    NSTextField *state = (NSTextField *)LBControl(window.contentView, @"assetState");
    LBChoose(window, @"criticality", @"High");
    LBMenuCommand(window, @selector(save:));
    if (LBAppStore.local) [LBAppStore syncAndWait:NULL];
    Vehicle *rated = [LBServerObjects([Vehicle class], [NSPredicate predicateWithFormat:@"vehicleName == %@", @"Self-test Bicycle"]) firstObject];
    LBCheck(@"its State, In service; its Criticality chosen, High, the server's",
            [state.stringValue isEqualToString:@"In service"] && [rated.criticality isEqualToString:@"High"],
            [NSString stringWithFormat:@"%@, %@ (here %@); %@", state.stringValue, rated.criticality, bike.criticality, controller.lastError ?: @""]);
    /* A failure of it, and the downtime after it: out of service until
       it ended. */
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    Failure *dropped = (Failure *)LBAddRecord(controller, [Failure class]);
    dropped.timestamp = [NSDate dateWithTimeIntervalSinceNow:-6500];
    LBType(window, @"FailureMode", @"Chain drops");
    LBChoose(window, @"FailureCause", @"Maintenance");
    LBChoose(window, @"FailureImpact", @"Degraded");
    Failure *keptFailure = LBSaved(controller, dropped, @"the failure saved");
    LBCheck(@"the server has it: Chain drops (Maintenance), Degraded", [keptFailure.failureMode isEqualToString:@"Chain drops"]
                && [keptFailure.failureCause isEqualToString:@"Maintenance"] && [keptFailure.failureImpact isEqualToString:@"Degraded"],
            [NSString stringWithFormat:@"%@ %@ %@", keptFailure.failureMode, keptFailure.failureCause, keptFailure.failureImpact]);
    Downtime *stopped = (Downtime *)LBAddRecord(controller, [Downtime class]);
    stopped.timestamp = [NSDate dateWithTimeIntervalSinceNow:-6400];
    LBChoose(window, @"DowntimeFailure", dropped.lbTitle);
    Downtime *keptDowntime = LBSaved(controller, stopped, @"the downtime saved");
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBCheck(@"the downtime after the failure, the server's; the bicycle's State: Out of service",
            [keptDowntime.failure.id isEqual:dropped.id] && [state.stringValue isEqualToString:@"Out of service"],
            [NSString stringWithFormat:@"%@ / %@", keptDowntime.failure.id, state.stringValue]);
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    LBChooseRecord(controller, stopped);
    [controller.chosenRecords[NSStringFromClass([Downtime class])] setValue:[NSDate dateWithTimeIntervalSinceNow:-60] forKey:@"endedAt"];
    LBSaved(controller, stopped, @"the downtime ended");
    [tabs selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBCheck(@"ended: In service again", [state.stringValue isEqualToString:@"In service"], state.stringValue);
    [tabs selectTabViewItemWithIdentifier:@"records"];
    LBSpin();
    LBAddRecord(controller, [FillUp class]);
    LBType(window, @"FillUpMileageValue", @"1500");
    LBType(window, @"FillUpVolumeValue", @"1");
    LBType(window, @"FillUpFuel", @"Petrol");
    LBType(window, @"FillUpTotalValue", @"2");
    BOOL quiet = controller.quiet;
    controller.quiet = YES;
    LBMenuCommand(window, @selector(save:));
    controller.quiet = quiet;
    NSString *said = controller.lastError.localizedRecoverySuggestion ?: controller.lastError.localizedDescription ?: @"";
    /* A bicycle uses no fuel: what is never filled up. */
    LBCheck(@"a fill-up of a bicycle refused, in the model's words", controller.store.context.hasChanges && controller.lastError
                && [said rangeOfString:@"Only an asset that uses a fuel is filled up."].location != NSNotFound,
            said);
    [controller.store.context rollback];
    [controller readAgain];
}

/* MainTrack's store (Tests/maintrack-store.sql, a fixture of the bundle's),
   as File > Import… takes it with no vehicle chosen:
   its bikes made the user's bicycles, on the server; imported again,
   nothing made. */
static void LBMainTrackSteps(LBMainWindowController *controller) {
    NSString *sqlPath = [LBTestCase fixture:@"maintrack-store.sql"];
    NSString *sql = sqlPath ? [NSString stringWithContentsOfFile:sqlPath encoding:NSUTF8StringEncoding error:NULL] : nil;
    LBCheck(@"MainTrack's store to import (the fixture)", sql != nil, sqlPath ?: @"not given");
    if (!sql) return;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"lb-self-test-Maintrack.sqlite"];
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    sqlite3 *db = NULL;
    char *failed = NULL;
    BOOL made = sqlite3_open(path.UTF8String, &db) == SQLITE_OK && sqlite3_exec(db, sql.UTF8String, NULL, NULL, &failed) == SQLITE_OK;
    if (db) sqlite3_close(db);
    LBCheck(@"MainTrack's store made", made, failed ? @(failed) : nil);
    if (!made) return;
    NSUInteger count = 0, skipped = 0;
    NSError *error = nil;
    BOOL done = [controller importFile:[NSURL fileURLWithPath:path] intoVehicle:nil made:&count skipped:&skipped error:&error];
    LBCheck(@"MainTrack's store imported with no vehicle chosen: 28 made (its bikes, a catalog of its parts' items and units, what happened)",
            done && count == 28 && skipped == 0,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)count, (unsigned long)skipped]);
    NSArray *listed = [controller.vehicles.arrangedObjects valueForKey:NSStringFromSelector(@selector(vehicleName))];
    LBCheck(@"its bikes listed: Commuter, Old Frame", [listed containsObject:@"Commuter"] && [listed containsObject:@"Old Frame"], listed);
    if (LBAppStore.local) [LBAppStore syncAndWait:NULL];
    Vehicle *there = LBVehicleNamed(@"Commuter");
    NSUInteger trips = 0, changes = 0;
    for (Record *record in there.records) {
        [record.managedObjectContext refreshObject:record mergeChanges:NO];
        if ([record isKindOfClass:[Trip class]]) trips++;
        if ([record isKindOfClass:[ComponentChange class]]) changes++;
    }
    LBCheck(@"the server has Commuter, a bicycle, its 3 trips and 6 component changes", [there.lb_kind isEqualToString:@"Bicycle"]
                && trips == 3 && changes == 6,
            [NSString stringWithFormat:@"%@: %lu trips, %lu changes; issues %@", there.lb_kind, (unsigned long)trips, (unsigned long)changes,
                                       [LBAppStore.local.issues valueForKey:@"message"]]);
    done = [controller importFile:[NSURL fileURLWithPath:path] intoVehicle:nil made:&count skipped:&skipped error:&error];
    LBCheck(@"imported again: nothing made, 27 there", done && count == 0 && skipped == 27,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)count, (unsigned long)skipped]);
    [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
}

/* File > Import from InvenTree…: its item, its connect view
   (InvenTreeConnect.xib) loaded and connected; then InvenTree's API
   answered from Tests/inventree (made up; a fixture of the bundle's),
   imported as the menu does without its sheets into
   a catalog of the user's: 29 made, on the server; imported again, nothing
   made. */
static void LBInvenTreeSteps(LBMainWindowController *controller) {
    NSMenuItem *file = [NSApp.mainMenu itemWithTitle:@"File"];
    NSMenuItem *item = [file.submenu itemWithTitle:@"Import from InvenTree…"];
    LBCheck(@"File > Import from InvenTree…, its action the window's", item && [NSStringFromSelector(item.action) isEqualToString:@"importFromInvenTree:"],
            item ? NSStringFromSelector(item.action) : [file.submenu.itemArray valueForKey:@"title"]);
    NSArray *objects = nil;
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"InvenTreeConnect" bundle:[NSBundle bundleForClass:[LBMainWindowController class]]];
    BOOL loaded = [nib instantiateWithOwner:controller topLevelObjects:&objects];
    LBCheck(@"InvenTreeConnect.xib loaded: its view, its address field and its token's (secure) connected, in the view",
            loaded && controller.inventreeConnectView && [controller.inventreeAddressField isDescendantOf:controller.inventreeConnectView]
                && [controller.inventreeTokenField isKindOfClass:[NSSecureTextField class]]
                && [controller.inventreeTokenField isDescendantOf:controller.inventreeConnectView] && controller.inventreeAddressField.isEditable,
            [NSString stringWithFormat:@"%d %@ %@ %@", loaded, controller.inventreeConnectView, controller.inventreeAddressField,
                                       controller.inventreeTokenField]);
    controller.inventreeConnectView = nil;
    controller.inventreeAddressField = nil;
    controller.inventreeTokenField = nil;

    NSString *folder = [LBTestCase fixture:@"inventree"];
    LBCheck(@"InvenTree's answers to import (the fixture)", folder != nil, @"not given");
    if (!folder) return;
    LBImport * (^read)(void) = ^LBImport * {
        return [LBImport importOfInvenTree:[NSURL URLWithString:@"https://inventree.example.org/"] token:@"none"
                                     fetch:^NSData *(NSString *path, NSError **failure) {
                                         if (![path containsString:@"offset=0"]) return [@"{\"count\":0,\"results\":[]}" dataUsingEncoding:NSUTF8StringEncoding];
                                         NSString *endpoint = [path componentsSeparatedByString:@"/?"].firstObject;
                                         NSString *name = [[endpoint stringByReplacingOccurrencesOfString:@"/" withString:@"_"] stringByAppendingPathExtension:@"json"];
                                         return [NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:name]];
                                     }
                                     error:NULL];
    };
    NSString *catalog = @"Self-test InvenTree";
    NSUInteger count = 0, skipped = 0;
    NSError *error = nil;
    LBImport *import = read();
    BOOL done = import && [controller importRecordsOf:import intoVehicle:nil catalogNamed:catalog made:&count skipped:&skipped error:&error];
    LBCheck(@"InvenTree's stock imported into a catalog of the user's: 29 made", done && count == 29,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)count, (unsigned long)skipped]);
    if (LBAppStore.local) [LBAppStore syncAndWait:NULL];
    LBSpin();
    /* The sync's line under the forms (MainWindow.xib): connected, and
       saying it synced, in no alarm. */
    if (LBAppStore.local) {
        NSTextField *line = controller.syncStatusField;
        LBCheck(@"the window's sync line: connected, \"Synced …\", not red", line && ![line isHidden] && [line.stringValue hasPrefix:@"Synced"]
                    && line.window == controller.window && !LBAppStore.local.signInRefused,
                line ? line.stringValue : @"not connected");
    }
    Catalog *there = nil;
    for (Catalog *each in controller.store.user.ownedCatalogs) if ([each.catalogName isEqualToString:catalog]) there = each;
    [there.managedObjectContext refreshObject:there mergeChanges:NO];
    LBCheck(@"the server has its 3 items, 2 orders, its supplier parts", there.stockItems.count == 3 && there.purchaseOrders.count == 2
                && [[there.stockItems valueForKeyPath:@"@sum.supplierItems.@count"] integerValue] == 3,
            [NSString stringWithFormat:@"%lu items, %lu orders; issues %@", (unsigned long)there.stockItems.count,
                                       (unsigned long)there.purchaseOrders.count, [LBAppStore.local.issues valueForKey:@"message"]]);
    done = [controller importRecordsOf:read() intoVehicle:nil catalogNamed:catalog made:&count skipped:&skipped error:&error];
    LBCheck(@"imported again: nothing made", done && count == 0 && skipped > 0,
            error ?: [NSString stringWithFormat:@"%lu made, %lu there", (unsigned long)count, (unsigned long)skipped]);

    /* What it was bought for: the unit cost of each item, and of its
       supplier's, from InvenTree's stock items' purchase prices. */
    StockItem *mini = nil, *cable = nil;
    for (StockItem *each in there.stockItems) {
        if ([each.itemName isEqualToString:@"Mini PC N100"]) mini = each;
        if ([each.itemName isEqualToString:@"USB-C cable 1m"]) cable = each;
    }
    LBCheck(@"unit costs from what InvenTree's stock was bought for: the Mini PC 250, the cables' average 3.25; its supplier's the same",
            LBIs(mini.unitCostAmount, @"250") && LBIs(cable.unitCostAmount, @"3.25")
                && LBIs([mini.supplierItems.anyObject supplierCostAmount], @"250"),
            [NSString stringWithFormat:@"%@ %@ %@", mini.unitCostAmount, cable.unitCostAmount, [mini.supplierItems.anyObject supplierCostAmount]]);

    /* A place added for it first, as the user did: Kitchen, under the
       warehouse it is kept at, in the catalog's settings, saved. */
    Location *held = [(Holding *)[LBServerObjects([Holding class], [NSPredicate predicateWithFormat:@"stockItem.id == %@", mini.id]) firstObject] location];
    LBCatalogSettingsWindowController *places = [[LBCatalogSettingsWindowController alloc] initWithStore:LBAppStore catalog:there];
    places.quiet = YES;
    [places showTab:@"warehouses"];
    LBSpin();
    for (Warehouse *each in places.warehouseList.arrangedObjects) {
        if ([each.id isEqual:held.warehouse.id]) [places.warehouseList setSelectedObjects:@[ each ]];
    }
    LBSpin();
    LBClick(places.window, @"addLocation");
    LBTypeInRow(places.window, @"the new place's name", @"Kitchen");
    LBSavedIn(places, @"Kitchen added under the item's warehouse");
    [places close];

    /* Its unit, in the item's window: the Units tab lists it by its
       serial; the stock window finds the item by it, as a scanner types
       it. Then moved, as a user moves it: 1 from where it is to another
       place, by Transfer and its sheet. */
    LBStockItemWindowController *card = [[LBStockItemWindowController alloc] initWithStore:LBAppStore item:mini catalog:there];
    card.quiet = YES;
    [card showWindow:nil];
    LBSpin();
    [card.cardTabs selectTabViewItemWithIdentifier:@"units"];
    LBSpin();
    LBCheck(@"the Units tab: the Mini PC's unit, N100-0001", [[card.stockUnits valueForKey:@"serialNumber"] isEqualToArray:@[ @"N100-0001" ]]
                && card.stockUnitsTable.numberOfRows == 1,
            [card.stockUnits valueForKey:@"serialNumber"]);
    NSString *unitWhere = card.stockUnitsTable.numberOfRows == 1 ? LBColumnText(card.stockUnitsTable, @"location", 0) : nil;
    StockUnit *miniUnit = card.stockUnits.firstObject;
    LBCheck(@"its Where: its location, in stock", miniUnit.location && [unitWhere isEqualToString:miniUnit.location.lbTitle],
            [NSString stringWithFormat:@"%@ / %@", unitWhere, miniUnit.location.lbTitle]);
    NSString *from = [card.holdings.firstObject lbLocationTitle];
    NSPopUpButton *to = (NSPopUpButton *)LBControl(card.window.contentView, @"stockTo");
    NSString *elsewhere = nil;
    for (NSString *title in to.itemTitles) if ([title hasSuffix:@"/ Kitchen"]) elsewhere = title;
    LBChoose(card.window, @"stockAt", from);
    LBChoose(card.window, @"stockTo", elsewhere);
    LBMoveStock(card, @"transfer", @"1", nil);
    /* The app syncs now and then: one while the sheet is open, the
       transfer it asks for not saved yet. */
    if (LBAppStore.local) [LBAppStore.local syncAndWait:NULL];
    LBSpin();
    LBClick(card.requestPanel, @"submitRequest");
    NSArray *asked = LBServerObjects([StockTransfer class], [NSPredicate predicateWithFormat:@"stockItem.id == %@", mini.id]);
    LBCheck(@"an imported unit's transfer asked for: requested, the sheet gone, nothing refused",
            asked.count == 1 && [[asked.firstObject transferState] isEqualToString:@"Requested"] && !card.window.attachedSheet,
            [NSString stringWithFormat:@"from %@ to %@: %@ %@", from, elsewhere, card.lastError.localizedDescription ?: @"", asked]);
    if (card.window.attachedSheet) [card dismissForm:nil];
    [card close];
}

/* Places' labels and an asset's, as the stock's are: the yard's and the
   room's printed by the server, each given a code; the Golf's, that printer chosen over the sheet; the room's code
   typed for the yard: asked first, not moved, then moved; the room's label
   by the server's record; a scan in Stock's search opens the place. */
static void LBPlaceLabelSteps(LBMainWindowController *controller, LBMaintenanceController *maintenance, FunctionalLocation *yard, FunctionalLocation *room,
                              Vehicle *golf) {
    NSWindow *window = controller.window;
    Printer *printer = [Printer lb_newNamed:@"Zebra" inContext:controller.context];
    printer.printerAddress = [NSProcessInfo processInfo].environment[@"LB_PRINTERS"] ?: @"";
    NSError *error = nil;
    LBCheck(@"a printer", [controller.store saveContext:controller.context error:&error], error);
    LBClick(window, @"printPlaceLabels");
    LBPicker *picker = maintenance.placePicker;
    LBCheck(@"Print Labels… under Locations: the places, those with no label ticked", picker && picker.chosenObjects.count == maintenance.placeRows.count, picker.countText);
    if (!picker) return;
    LBClick(picker.panel, @"pickerChoose");
    LBSpin();
    LBCheck(@"printed: each a code, to stick on", [yard.assetTag hasPrefix:@"PL-"] && [room.assetTag hasPrefix:@"PL-"]
                && [room.lbLabelState isEqual:@"To stick on"] && ![room.assetTag isEqual:yard.assetTag] && [[LBServerOf(room) assetTag] isEqual:room.assetTag],
            controller.lastError ?: room.assetTag);
    [maintenance printLabelsOf:@[ golf ]];
    LBPicker *printers = maintenance.labelPrinterPicker;
    LBCheck(@"an asset's: the printer, or the sheet", printers.rows.count == 2 && [printers.chosenObjects isEqualToArray:@[ printer ]], printers.countText);
    if (printers) LBClick(printers.panel, @"pickerChoose");
    LBSpin();
    LBCheck(@"printed by the server", [golf.stockUnit.lbLabelState isEqual:@"To stick on"] && golf.lb_tag.length, controller.lastError ?: golf.lb_tag);

    [maintenance.placesList setSelectedObjects:@[ yard ]];
    LBSpin();
    LBCheck(@"the yard's label, printed", yard.label && [LBServerOf(yard) label], yard.label);
    LBType(window, @"placeCode", @"YARD-1");
    [controller.store syncAndWait:NULL];
    LBSpin();
    LBCheck(@"a code of its own typed: the label printed with the other one is no longer its, at the server neither", [yard.assetTag isEqual:@"YARD-1"]
                && !yard.label && [[LBServerOf(yard) assetTag] isEqual:@"YARD-1"] && ![LBServerOf(yard) label],
            controller.lastError ?: [NSString stringWithFormat:@"%@: here %@, there %@", yard.assetTag, yard.label.id, [(Label *)[LBServerOf(yard) label] id]]);
    NSString *code = [room.assetTag copy], *its = [yard.assetTag copy];
    LBType(window, @"placeCode", code);
    LBSpin();
    LBCheck(@"the room's code typed for the yard: asked first; not moved, both as they were", [controller.lastAsked containsString:code]
                && [yard.assetTag isEqual:its] && [room.assetTag isEqual:code], controller.lastAsked);
    LBCheck(@"and its field says its own again", [[(NSTextField *)LBControl(window.contentView, @"placeCode") stringValue] isEqual:its], its);
    controller.movesLabels = YES;
    LBType(window, @"placeCode", code);
    LBSpin();
    LBCheck(@"moved: the yard's, the room with none; the server's the same", [yard.assetTag isEqual:code] && !room.assetTag && !room.label
                && [[LBServerOf(yard) assetTag] isEqual:code] && ![LBServerOf(room) assetTag], controller.lastError ?: yard.assetTag);
    LBCheck(@"who gave it is kept", [[yard.tagAssignments.allObjects valueForKey:@"assetTag"] containsObject:code], yard.tagAssignments);
    LBCheck(@"its label scanned: Locations, the yard chosen", [controller.workspace showPlace:[LBTags placeTagged:code inContext:controller.context]]
                && maintenance.placesList.selectedObjects.firstObject == yard, maintenance.placesList.selectedObjects);
    [controller.context deleteObject:printer];
    LBCheck(@"the printer removed", [controller.store saveContext:controller.context error:&error], error);
}

/* Maintenance's Locations and Crews, as a user: a site, then an area
   within it, each in the model's form SetUpPlace; the Golf installed in
   the area (InstallAsset), in it and in the site, and among its records
   (RecordInstallation); a crew (SetUpCrew), the user a member from today
   (AddCrewMember), covering the site (the picker): the area's crews say
   so. The Golf taken away; the area, then the site, removed. Each at the
   server. */
static void LBPlacesSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    NSFetchRequest *mine = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Vehicle class])];
    mine.predicate = [NSPredicate predicateWithFormat:@"id == %@", kept.id];
    Vehicle *golf = [[controller.context executeFetchRequest:mine error:NULL] firstObject];
    LBCheck(@"the Golf, in the window's context", golf != nil, kept.id);
    if (!golf) return;
    LBWorkspace *workspace = controller.workspace;
    User *user = controller.store.user;
    LBMenuCommand(window, @selector(showLocations:));
    LBSpin();
    LBMaintenanceController *maintenance = workspace.maintenance;
    LBCheck(@"Go > Locations: Maintenance's Locations, the sidebar's row chosen",
            [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"locations"] && workspace.sidebar.selectedRow == LBSidebarRow(@"Locations")
                && maintenance.placesTable && maintenance.placeAssetsTable && maintenance.placePanel && maintenance.installPanel,
            maintenance.tabs.selectedTabViewItem.identifier);

    LBClick(window, @"newPlace");
    LBCheck(@"New Place…: the sheet, the form SetUpPlace, a site", window.attachedSheet == maintenance.placePanel
                && [maintenance.placeForm.session.form.name isEqual:@"SetUpPlace"]
                && [[maintenance.placeForm valueForKey:@"placeKind"] isEqual:@"Site"],
            [maintenance.placeForm valueForKey:@"placeKind"]);
    LBType(maintenance.placePanel, @"placeName", @"Leipzig yard");
    LBClick(maintenance.placePanel, @"savePlace");
    FunctionalLocation *yard = maintenance.placesList.selectedObjects.firstObject;
    LBCheck(@"saved: the yard listed and chosen, a site, the user's; at the server",
            !window.attachedSheet && [yard.placeName isEqual:@"Leipzig yard"] && [yard.placeKind isEqual:@"Site"] && yard.keeper == user
                && [LBServerObjects([FunctionalLocation class], [NSPredicate predicateWithFormat:@"placeName == 'Leipzig yard'"]) count] == 1,
            maintenance.lastRefusal ?: yard.placeName);
    if (!yard) return;

    LBClick(window, @"newPlace");
    LBCheck(@"New Place… with the yard chosen: an area within it", [[maintenance.placeForm valueForKey:@"placeKind"] isEqual:@"Area"]
                && [maintenance.placeForm valueForKey:@"container"] == yard,
            [maintenance.placeForm valueForKey:@"placeKind"]);
    LBType(maintenance.placePanel, @"placeName", @"Generator room");
    LBClick(maintenance.placePanel, @"savePlace");
    FunctionalLocation *room = maintenance.placesList.selectedObjects.firstObject;
    [maintenance.placesList setSelectedObjects:@[ yard ]];
    LBClick(window, @"editPlace");
    LBCheck(@"the yard's own form: not within itself, nor the room", maintenance.placeForm && ![maintenance.placeForm.choices[@"container"] count],
            maintenance.placeForm.choices[@"container"]);
    LBClick(maintenance.placePanel, @"cancelPlace");
    [maintenance.placesList setSelectedObjects:@[ room ]];
    LBCheck(@"the room within the yard, listed after it, indented",
            room.container == yard && [maintenance.placeRows isEqualToArray:(@[ yard, room ])] && [room.lbTreeTitle hasPrefix:@" "]
                && [room.lbPath isEqual:@"Leipzig yard / Generator room"],
            [maintenance.placeRows valueForKey:@"lbTreeTitle"]);
    if (room.container != yard) return;

    LBClick(window, @"installAsset");
    LBCheck(@"Install…: the sheet, the form InstallAsset, the Golf at the room",
            window.attachedSheet == maintenance.installPanel && [maintenance.installForm.session.form.name isEqual:@"InstallAsset"]
                && [maintenance.installForm valueForKey:@"vehicle"] == golf && [maintenance.installForm valueForKey:@"installedAt"] == room,
            maintenance.installForm.session.form.name);
    Installation *installation = (Installation *)maintenance.installForm.object;
    LBClick(maintenance.installPanel, @"saveInstall");
    LBCheck(@"installed: the Golf in the room, and in the yard; the server's says so", !window.attachedSheet && golf.installedAt == room
                && [room.lbAssets containsObject:golf] && [yard.lbAssets containsObject:golf]
                && [[LBServerOf(golf) valueForKeyPath:@"installedAt.placeName"] isEqual:@"Generator room"],
            maintenance.lastRefusal ?: golf.lbPlaceText);
    LBChooseRecord(controller, installation);
    LBFormValues *record = controller.chosenRecords[NSStringFromClass([Installation class])];
    LBCheck(@"the installation among the Golf's records: its tab the model's RecordInstallation, at the room",
            [controller.recordForms.selectedTabViewItem.identifier isEqual:@"Installation"]
                && [record.session.form.name isEqual:@"RecordInstallation"] && [record valueForKey:@"installedAt"] == room,
            [NSString stringWithFormat:@"%@, tab %@, at %@", record.session.form.name, controller.recordForms.selectedTabViewItem.identifier,
                                       [[record valueForKey:@"installedAt"] valueForKey:@"lbPath"]]);
    LBPlaceLabelSteps(controller, maintenance, yard, room, golf);
    [maintenance.placesList setSelectedObjects:@[ yard ]];
    LBSpin();
    LBCheck(@"the yard chosen: the Golf under it, installed at the room",
            [maintenance.placeAssetsList.arrangedObjects containsObject:golf] && [golf.lbPlaceText isEqual:@"Leipzig yard / Generator room"],
            [maintenance.placeAssetsList.arrangedObjects valueForKey:@"vehicleName"]);

    /* The asset picker's Area: every place, the room narrowing it to the
       Golf, the yard too (the room is within it). */
    LBMenuCommand(window, @selector(showWorkOrders:));
    LBSpin();
    LBClick(window, @"workOrderAssetFilterChoose");
    LBPicker *assets = maintenance.assetPicker;
    LBCheck(@"the asset picker: an Area column, the Golf's the room; Area: all, the yard, the room",
            assets && ![assets.scopeButton isHidden] && [[assets.table tableColumnWithIdentifier:@"column2"].headerCell.stringValue isEqual:@"Area"]
                && [assets.scopeButton.itemTitles isEqualToArray:(@[ @"All areas", yard.lbTreeTitle, room.lbTreeTitle ])]
                && [[[assets.rows filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"object == %@", golf]].firstObject column2]
                    isEqual:@"Leipzig yard / Generator room"],
            assets.scopeButton.itemTitles);
    for (NSUInteger scope = 1; scope <= 2; scope++) {
        [assets.scopeButton selectItemAtIndex:(NSInteger)scope];
        [assets search:assets.scopeButton];
        LBCheck([NSString stringWithFormat:@"Area: %@, the Golf alone", assets.scopeButton.titleOfSelectedItem],
                [[assets.list.arrangedObjects valueForKey:@"object"] isEqualToArray:@[ golf ]],
                [assets.list.arrangedObjects valueForKey:@"column0"]);
    }
    LBClick(assets.panel, @"pickerCancel");

    LBMenuCommand(window, @selector(showCrews:));
    LBSpin();
    LBClick(window, @"newCrew");
    LBCheck(@"New Crew…: the sheet, the form SetUpCrew", window.attachedSheet == maintenance.crewPanel
                && [maintenance.crewForm.session.form.name isEqual:@"SetUpCrew"],
            maintenance.crewForm.session.form.name);
    NSView *crewNameField = LBControl(maintenance.crewPanel.contentView, @"crewName");
    LBCheck(@"its name's hint beside it, from the model",
            [LBHintAt(maintenance.fieldIssues, crewNameField) isEqualToString:@"What the crew is called: Night shift, Leipzig crew."],
            LBHintAt(maintenance.fieldIssues, crewNameField));
    LBClick(maintenance.crewPanel, @"saveCrew");
    LBCheck(@"Save with no name: refused, said at the name in words, no %{PROPERTY}@",
            window.attachedSheet == maintenance.crewPanel && LBSaidAt(maintenance.fieldIssues, crewNameField).length > 0
                && ![LBSaidAt(maintenance.fieldIssues, crewNameField) containsString:@"%"],
            LBSaidAt(maintenance.fieldIssues, crewNameField));
    LBType(maintenance.crewPanel, @"crewName", @"Leipzig crew");
    LBCheck(@"the name typed: nothing said at it", LBSaidAt(maintenance.fieldIssues, crewNameField).length == 0,
            LBSaidAt(maintenance.fieldIssues, crewNameField));
    LBClick(maintenance.crewPanel, @"saveCrew");
    Crew *crew = maintenance.crewsList.selectedObjects.firstObject;
    LBCheck(@"saved: the crew listed and chosen, the user's", !window.attachedSheet && [crew.crewName isEqual:@"Leipzig crew"] && crew.keeper == user,
            maintenance.lastRefusal ?: crew.crewName);
    if (!crew) return;
    LBClick(window, @"addCrewMember");
    LBCheck(@"+ under Members: the sheet, the form AddCrewMember, from today", window.attachedSheet == maintenance.memberPanel
                && [maintenance.memberForm.session.form.name isEqual:@"AddCrewMember"]
                && [[maintenance.memberForm valueForKey:@"fromDate"] isEqual:LBDay([NSDate date])],
            [maintenance.memberForm valueForKey:@"fromDate"]);
    LBChoose(maintenance.memberPanel, @"memberUser", user.lbTitle);
    LBClick(maintenance.memberPanel, @"saveMember");
    CrewMembership *membership = crew.lbMemberships.firstObject;
    LBCheck(@"the user a member, in force", !window.attachedSheet && membership.member == user && [membership.lbStandingText isEqual:@"In force"]
                && [crew.lbMembersText isEqual:user.lbTitle],
            maintenance.lastRefusal ?: membership.lbStandingText);

    LBClick(window, @"coverPlace");
    LBPicker *picker = maintenance.assetPicker;
    LBPickerRow *yardRow = nil;
    for (LBPickerRow *row in picker.rows) if (row.object == yard) yardRow = row;
    LBCheck(@"+ under Covers: the picker of the places", picker && window.attachedSheet == picker.panel && yardRow, [picker.rows valueForKey:@"column0"]);
    if (!yardRow) return;
    yardRow.chosen = YES;
    [picker rowTicked:nil];
    LBClick(picker.panel, @"pickerChoose");
    LBCheck(@"the yard covered: the crew covers it, the room's crews say so; at the server",
            [crew.lbPlaces isEqualToArray:@[ yard ]] && [room.lbCrewsText isEqual:@"Leipzig crew"]
                && [LBServerObjects([CrewCoverage class], [NSPredicate predicateWithFormat:@"crew.crewName == 'Leipzig crew'"]) count] == 1,
            crew.lbPlacesText);

    LBMenuCommand(window, @selector(showLocations:));
    [maintenance.placesList setSelectedObjects:@[ room ]];
    LBSpin();
    [maintenance.placeAssetsList setSelectedObjects:@[ golf ]];
    LBClick(window, @"takeAwayAsset");
    LBCheck(@"Take Away…: the Golf's installation, at no place", window.attachedSheet == maintenance.installPanel
                && [maintenance.installForm valueForKey:@"vehicle"] == golf && ![maintenance.installForm valueForKey:@"installedAt"],
            [maintenance.installForm valueForKey:@"installedAt"]);
    LBClick(maintenance.installPanel, @"saveInstall");
    LBCheck(@"taken away: the Golf nowhere, in neither place", !golf.installedAt && ![room.lbAssets containsObject:golf]
                && ![yard.lbAssets containsObject:golf],
            maintenance.lastRefusal ?: golf.lbPlaceText);

    [maintenance.placesList setSelectedObjects:@[ room ]];
    LBClick(window, @"removePlace");
    [maintenance.placesList setSelectedObjects:@[ yard ]];
    LBClick(window, @"removePlace");
    LBCheck(@"the room removed, then the yard: none left, here or at the server", maintenance.placeRows.count == 0
                && [LBServerObjects([FunctionalLocation class], nil) count] == 0,
            [maintenance.placeRows valueForKey:@"placeName"]);
}

/* Work at a place, as a crew's keeper orders it (docs/CSDP.md, Work at a
   place): a site; New Work Order… on Locations, the model's form
   RaisePlaceWorkOrder at it; Create shows its screen with Plan's sheet
   (PlanPlaceWorkOrder): planned for tomorrow, the user's; then Do the work
   from Go > Tasks (DoPlaceWorkOrder: who did it, no reading), done, closed
   by its process; Work Orders lists it at the site; the site not removed
   while it has work. Each at the server. */
static void LBPlaceWorkSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    User *user = controller.store.user;
    LBMenuCommand(window, @selector(showLocations:));
    LBSpin();
    LBMaintenanceController *maintenance = controller.workspace.maintenance;
    LBClick(window, @"newPlace");
    LBType(maintenance.placePanel, @"placeName", @"Leipzig yard");
    LBClick(maintenance.placePanel, @"savePlace");
    FunctionalLocation *yard = maintenance.placesList.selectedObjects.firstObject;
    LBCheck(@"the yard, chosen", [yard.placeName isEqual:@"Leipzig yard"], maintenance.lastRefusal);
    if (!yard) return;
    LBClick(window, @"newPlaceWork");
    LBCheck(@"New Work Order… on Locations: the sheet, the form RaisePlaceWorkOrder, at the yard",
            window.attachedSheet == maintenance.placeWorkPanel && [maintenance.placeWorkForm.session.form.name isEqual:@"RaisePlaceWorkOrder"]
                && [maintenance.placeWorkForm valueForKey:@"workPlace"] == yard,
            maintenance.placeWorkForm.session.form.name);
    if (window.attachedSheet != maintenance.placeWorkPanel) return;
    Service *order = (Service *)maintenance.placeWorkForm.object;
    LBType(maintenance.placeWorkPanel, @"placeWorkTitle", @"Sweep the yard");
    LBClick(maintenance.placeWorkPanel, @"createPlaceWork");
    LBWorkOrderWindowController *screen = (LBWorkOrderWindowController *)controller.workspace.shownScreen;
    Service *there = LBServerOf(order);
    LBCheck(@"created: at the yard, no asset, a draft, the server's; its screen with Plan's sheet (PlanPlaceWorkOrder)",
            [there.workPlace.placeName isEqual:@"Leipzig yard"] && !there.vehicle && [there.workState isEqual:LBWorkDraft]
                && [screen isKindOfClass:[LBWorkOrderWindowController class]] && window.attachedSheet == screen.planPlacePanel
                && [screen.planPlaceForm.session.form.name isEqual:@"PlanPlaceWorkOrder"] && screen.doPlacePanel && screen.placeWorkItems,
            maintenance.lastRefusal ?: screen.planPlaceForm.session.form.name);
    if (![screen isKindOfClass:[LBWorkOrderWindowController class]] || window.attachedSheet != screen.planPlacePanel) return;
    screen.quiet = YES;
    NSDate *tomorrow = LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], nil);
    LBSnapshot(screen.planPlacePanel, @"place-plan-sheet");
    [screen.planPlaceForm setValue:tomorrow forKey:@"plannedDate"];
    LBChoose(screen.planPlacePanel, @"placePlanAssignee", user.lbTitle);
    LBChoose(screen.planPlacePanel, @"placePlanState", @"Planned");
    LBClick(screen.planPlacePanel, @"placeSubmitPlan");
    there = LBServerOf(order);
    LBCheck(@"planned: for tomorrow, the user's, at the server; the sheet gone", [there.workState isEqual:LBWorkPlanned]
                && [there.plannedDate isEqual:tomorrow] && [there.assignee.email isEqual:user.email] && !window.attachedSheet,
            screen.lastError ?: there.workState);
    [screen close];
    maintenance.chosenAssets = nil;
    [maintenance reload];
    NSArray<LBCalendarEntry *> *planned = [LBCalendar entriesOfVehicles:@[] placeWork:maintenance.calendar.placeWork ?: @[]
                                                                   from:[NSDate date] to:[NSDate dateWithTimeIntervalSinceNow:3 * 86400]
                                                                   asOf:[NSDate date]];
    LBCheck(@"on the Calendar on its day, at the yard", [[planned valueForKey:@"object"] containsObject:order]
                && [[planned.firstObject vehicleTitle] isEqual:@"Leipzig yard"] && [planned.firstObject.day isEqual:LBDay(tomorrow)],
            [planned valueForKey:@"vehicleTitle"]);
    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = LBTasksOf(tasks, order, @[ @"Do the work" ]);
    LBCheck(@"then Do the work", [names isEqualToArray:@[ @"Do the work" ]], names);
    LBWorkOrderWindowController *doing = nil;
    for (NSUInteger i = 0; i < tasks.openTasks.count; i++) {
        if (![tasks.openTasks[i].businessKey isEqualToString:order.id.UUIDString]) continue;
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        doing = (LBWorkOrderWindowController *)tasks.stepWindow;
    }
    LBCheck(@"Do's sheet at once, its own: DoPlaceWorkOrder", [doing isKindOfClass:[LBWorkOrderWindowController class]]
                && window.attachedSheet == doing.doPlacePanel && [doing.doPlaceForm.session.form.name isEqual:@"DoPlaceWorkOrder"],
            doing.doPlaceForm.session.form.name);
    if (window.attachedSheet != doing.doPlacePanel) return;
    doing.quiet = YES;
    [doing.doPlaceForm setValue:[NSDate dateWithTimeIntervalSinceNow:-60] forKey:@"timestamp"];
    LBChoose(doing.doPlacePanel, @"placeDoDriver", user.lbTitle);
    LBChoose(doing.doPlacePanel, @"placeDoState", @"Done");
    LBClick(doing.doPlacePanel, @"placeAddWorkItem");
    LBTypeInCell(doing.doPlacePanel, @"placeWorkItemsTable", 0, @"Swept");
    LBClick(doing.doPlacePanel, @"placeSubmitDo");
    there = LBServerOf(order);
    for (int i = 0; i < 50 && ![there.workState isEqualToString:LBWorkClosed]; i++) {
        LBSpin();
        there = LBServerOf(order);
    }
    LBCheck(@"done, its task Swept: closed by its process, at the server", [there.workState isEqual:LBWorkClosed]
                && [[there.serviceItems valueForKey:@"task"] containsObject:@"Swept"],
            doing.lastError ?: there.workState);
    [doing close];

    LBMenuCommand(window, @selector(showWorkOrders:));
    LBSpin();
    maintenance.chosenAssets = nil;
    maintenance.workOrderState = 2;
    [maintenance reload];
    LBCheck(@"Work Orders, all assets: the yard's work listed, at the yard", [maintenance.workOrders containsObject:order]
                && [order.lbAssetText isEqual:@"Leipzig yard"],
            [maintenance.workOrders valueForKey:@"lbAssetText"]);
    LBMenuCommand(window, @selector(showLocations:));
    [maintenance.placesList setSelectedObjects:@[ yard ]];
    LBClick(window, @"removePlace");
    LBCheck(@"the yard not removed: it has work", [maintenance.placeRows containsObject:yard], maintenance.placeRows);
}

/* The tags read back from the labels' QR codes: each page drawn as the
   printer has it, the codes found in it (Core Image, on macOS). */
static NSArray<NSString *> *LBReadLabels(LBLabelsView *view) {
    NSMutableArray<NSString *> *read = [NSMutableArray array];
#ifndef GNUSTEP
    CIDetector *detector = [CIDetector detectorOfType:CIDetectorTypeQRCode context:nil options:@{ CIDetectorAccuracy: CIDetectorAccuracyHigh }];
    for (NSUInteger i = 0; i < view.labels.count; i++) {
        NSRect code = [view rectOfCodeAt:i];
        NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:code];
        [view cacheDisplayInRect:code toBitmapImageRep:bitmap];
        CIImage *image = [[CIImage alloc] initWithBitmapImageRep:bitmap];
        for (CIQRCodeFeature *feature in [detector featuresInImage:image]) [read addObject:feature.messageString ?: @""];
    }
#endif
    return read;
}

/* Tags, as a user labels the assets: the Golf's typed on its page (a label
   already on it), saved; Print Labels… under Assets, the Golf and the Polo
   ticked: a label each, the Polo's tag the server's next, and saved, each
   label's QR code its tag. Each at the server. */
static void LBTagSteps(LBMainWindowController *controller, Vehicle *kept, Vehicle *keptToo) {
    NSWindow *window = controller.window;
    NSFetchRequest *mine = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Vehicle class])];
    mine.predicate = [NSPredicate predicateWithFormat:@"id == %@", kept.id];
    Vehicle *golf = [[controller.context executeFetchRequest:mine error:NULL] firstObject];
    mine.predicate = [NSPredicate predicateWithFormat:@"id == %@", keptToo.id];
    Vehicle *polo = [[controller.context executeFetchRequest:mine error:NULL] firstObject];
    LBCheck(@"the two cars, in the window's context", golf && polo && golf.stockUnit && polo.stockUnit, golf.stockUnit);
    if (!golf.stockUnit || !polo.stockUnit) return;
    [controller.workspace showAsset:golf];
    LBSpin();
    LBType(window, @"assetTag", @"GOLF-01");
    LBMenuCommand(window, @selector(save:));
    StockUnit *there = LBServerOf(golf.stockUnit);
    LBCheck(@"the Golf's tag typed on its page, saved: the server's unit's", [golf.lb_tag isEqual:@"GOLF-01"] && [there.assetTag isEqual:@"GOLF-01"],
            controller.lastError ?: there.assetTag);

    LBMenuCommand(window, @selector(showAssets:));
    LBSpin();
    LBMaintenanceController *maintenance = controller.workspace.maintenance;
    maintenance.chosenAssets = nil;
    LBClick(window, @"printLabels");
    LBPicker *picker = maintenance.assetPicker;
    LBCheck(@"Print Labels…: the picker of the assets", picker && window.attachedSheet == picker.panel, picker);
    if (!picker) return;
    for (LBPickerRow *row in picker.rows) row.chosen = row.object == golf || row.object == polo;
    [picker rowTicked:nil];
    LBClick(picker.panel, @"pickerChoose");
    LBLabelsView *labels = (LBLabelsView *)maintenance.lastLabels;
    NSString *poloTag = polo.lb_tag;
    NSArray *tags = [labels.labels valueForKey:@"tag"];
    LBCheck(@"a label each: the Golf's tag as typed, the Polo's the next number (LB-…), saved; one page, codes of 21 modules",
            [labels isKindOfClass:[LBLabelsView class]] && labels.labels.count == 2 && [tags containsObject:@"GOLF-01"]
                && [poloTag hasPrefix:@"LB-"] && poloTag.length == 8 && [tags containsObject:poloTag]
                && [[LBServerOf(polo.stockUnit) assetTag] isEqual:poloTag] && labels.pageCount == 1
                && [[labels.labels valueForKeyPath:@"code.size"] isEqualToArray:(@[ @21, @21 ])],
            [NSString stringWithFormat:@"%@ %@", tags, controller.lastError]);
    LBCheck(@"the Polo found by its tag", [LBTags unitTagged:poloTag inContext:controller.context] == polo.stockUnit, poloTag);
#ifndef GNUSTEP
    NSArray *read = LBReadLabels(labels);
    LBCheck(@"each label's QR code read back: its tag", [read isEqualToArray:tags], read);
#endif

    /* The Polo's label on the Golf: asked, then moved. */
    [controller.workspace showAsset:golf];
    LBSpin();
    LBType(window, @"assetTag", poloTag);
    LBMenuCommand(window, @selector(save:));
    LBCheck(@"the Polo's tag typed on the Golf's page: asked, not moved", [controller.lastAsked containsString:poloTag]
                && [golf.lb_tag isEqual:@"GOLF-01"] && [polo.lb_tag isEqual:poloTag] && !controller.lastError, controller.lastAsked);
    controller.movesLabels = YES;
    LBType(window, @"assetTag", poloTag);
    LBMenuCommand(window, @selector(save:));
    LBSpin();
    LBCheck(@"moved: the Golf's, the Polo with none, the server's the same", [golf.lb_tag isEqual:poloTag] && !polo.lb_tag
                && [[LBServerOf(golf.stockUnit) assetTag] isEqual:poloTag] && ![LBServerOf(polo.stockUnit) assetTag], controller.lastError ?: golf.lb_tag);
    controller.movesLabels = NO;
}

/* A job, as a user plans one (docs/CSDP.md, A job): New Job… under Work
   Orders, the Golf and a second car chosen in the picker, its title typed;
   Create makes the job and an order of each, the job's screen shown with
   Plan's sheet (PlanJob). Its Plan the job, from Go > Tasks: planned for
   tomorrow, assigned to the user; each order then planned so, its own Plan
   the work done (Do the work next). Each at the server. */
static void LBJobSteps(LBMainWindowController *controller, Vehicle *kept, Vehicle *keptToo) {
    NSWindow *window = controller.window;
    NSFetchRequest *mine = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Vehicle class])];
    mine.predicate = [NSPredicate predicateWithFormat:@"id IN %@", @[ kept.id, keptToo.id ]];
    NSArray<Vehicle *> *cars = [controller.context executeFetchRequest:mine error:NULL];
    LBCheck(@"the two cars, in the window's context", cars.count == 2, cars);
    if (cars.count != 2) return;
    LBMenuCommand(window, @selector(showWorkOrders:));
    LBSpin();
    LBMaintenanceController *maintenance = controller.workspace.maintenance;
    maintenance.chosenAssets = nil;
    LBClick(window, @"newJob");
    LBCheck(@"New Job…: the sheet, the form RaiseJob, no assets yet", window.attachedSheet == maintenance.jobPanel
                && [maintenance.jobForm.session.form.name isEqual:@"RaiseJob"] && maintenance.jobAssets.count == 0,
            maintenance.jobForm.session.form.name);
    if (window.attachedSheet != maintenance.jobPanel) return;
    LBSnapshot(maintenance.jobPanel, @"new-job-sheet");
    LBType(maintenance.jobPanel, @"jobTitle", @"Oil service");
    LBClick(maintenance.jobPanel, @"createJob");
    LBCheck(@"Create with no assets: refused, said", window.attachedSheet == maintenance.jobPanel && [maintenance.lastRefusal hasPrefix:@"Choose its assets"],
            maintenance.lastRefusal);
    LBClick(maintenance.jobPanel, @"chooseJobAssets");
    LBPicker *picker = maintenance.assetPicker;
    for (LBPickerRow *row in picker.rows) row.chosen = [cars containsObject:row.object];
    [picker rowTicked:nil];
    LBClick(picker.panel, @"pickerChoose");
    LBCheck(@"Choose…: the two cars, said", [[NSSet setWithArray:maintenance.jobAssets] isEqualToSet:[NSSet setWithArray:cars]]
                && [maintenance.jobAssetsText containsString:@" and "],
            maintenance.jobAssetsText);
    Job *job = (Job *)maintenance.jobForm.object;
    LBClick(maintenance.jobPanel, @"createJob");
    LBJobWindowController *screen = (LBJobWindowController *)controller.workspace.shownScreen;
    NSArray<Service *> *orders = job.lbOrders;
    LBCheck(@"created: the job's screen (Job.xib loaded, connected), Plan's sheet over it (PlanJob); an order of each car, drafts",
            [screen isKindOfClass:[LBJobWindowController class]] && screen.ordersList && screen.ordersTable && screen.planPanel
                && window.attachedSheet == screen.planPanel && [screen.planForm.session.form.name isEqual:@"PlanJob"]
                && [[NSSet setWithArray:[orders valueForKey:@"vehicle"]] isEqualToSet:[NSSet setWithArray:cars]]
                && [[orders valueForKey:@"workState"] isEqualToArray:(@[ LBWorkDraft, LBWorkDraft ])]
                && [[orders valueForKey:@"title"] isEqualToArray:(@[ @"Oil service", @"Oil service" ])]
                && [[LBServerObjects([Service class], [NSPredicate predicateWithFormat:@"job.id == %@", job.id]) valueForKey:@"workState"] count] == 2,
            maintenance.lastRefusal ?: screen);
    if (![screen isKindOfClass:[LBJobWindowController class]]) return;
    screen.quiet = YES;
    LBCheck(@"its screen lists its orders, Draft", screen.orders.count == 2 && [job.lbStateText isEqual:@"Draft"], job.lbStateText);
    [screen dismissForm:nil];

    LBTasksWindowController *tasks = LBTasksWindow();
    NSArray *names = LBTasksOf(tasks, job, @[ @"Plan the job" ]);
    LBCheck(@"its process started: Plan the job, whoever raised it's", [names isEqualToArray:@[ @"Plan the job" ]], names);
    LBJobWindowController *planning = nil;
    for (NSUInteger i = 0; i < tasks.openTasks.count; i++) {
        if (![tasks.openTasks[i].businessKey isEqualToString:job.id.UUIDString]) continue;
        LBShown(tasks);
        [tasks.table selectRowIndexes:[NSIndexSet indexSetWithIndex:i] byExtendingSelection:NO];
        LBClick(LBShown(tasks), @"open");
        planning = (LBJobWindowController *)tasks.stepWindow;
    }
    LBCheck(@"opened in the job's screen, Plan's sheet at once", [planning isKindOfClass:[LBJobWindowController class]]
                && window.attachedSheet == planning.planPanel,
            planning);
    if (![planning isKindOfClass:[LBJobWindowController class]]) return;
    planning.quiet = YES;
    NSDate *tomorrow = LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], nil);
    [planning.planForm setValue:tomorrow forKey:@"plannedDate"];
    LBChoose(planning.planPanel, @"planAssignee", controller.store.user.lbTitle);
    LBClick(planning.planPanel, @"submitPlan");
    Job *there = LBServerOf(job);
    LBCheck(@"planned: the server's job, for tomorrow, the user's; the sheet gone", [there.plannedDate isEqual:tomorrow]
                && [there.assignee.email isEqual:controller.store.user.email] && !window.attachedSheet,
            planning.lastError ?: there.plannedDate);
    for (Service *order in orders) {
        names = LBTasksOf(tasks, order, @[ @"Do the work" ]);
        Service *planned = LBServerOf(order);
        LBCheck([NSString stringWithFormat:@"%@'s order: planned for tomorrow, the user's; its Plan the work done, Do the work next", order.lbAssetText],
                [planned.workState isEqual:LBWorkPlanned] && [planned.plannedDate isEqual:tomorrow]
                    && [planned.assignee.email isEqual:controller.store.user.email] && [names isEqualToArray:@[ @"Do the work" ]],
                [NSString stringWithFormat:@"%@ %@ %@", planned.workState, planned.plannedDate, names]);
    }
    NSArray<LBCalendarEntry *> *onCalendar = [LBCalendar entriesOfVehicles:cars placeWork:@[] from:[NSDate date]
                                                                         to:[NSDate dateWithTimeIntervalSinceNow:3 * 86400] asOf:[NSDate date]];
    NSArray *jobRows = [onCalendar filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"kindText == 'Job'"]];
    LBCheck(@"on the Calendar of both cars: the job, one row tomorrow (0 of 2 done), not its orders",
            jobRows.count == 1 && [[jobRows.firstObject object] isEqual:job] && [[jobRows.firstObject detail] hasPrefix:@"0 of 2 done"]
                && ![[onCalendar valueForKey:@"object"] containsObject:orders.firstObject],
            [onCalendar valueForKey:@"title"]);

    /* One put off: out of the job, on its own, a week on. */
    [planning.ordersList setSelectedObjects:@[]];
    LBCheck(@"none chosen: nothing to put off", planning.putOffPanel && !planning.canPutOff, nil);
    [planning.ordersList setSelectedObjects:@[ planning.orders.firstObject ]];
    LBSpin();
    NSUUID *putOff = planning.orders.firstObject.id;
    LBClick(window, @"putOff");
    LBCheck(@"Put Off…: its sheet, the day a week on", window.attachedSheet == planning.putOffPanel
                && [planning.putOffDate isEqual:[tomorrow dateByAddingTimeInterval:7 * 86400]] && planning.putOffText.length,
            planning.putOffDate);
    LBSnapshot(planning.putOffPanel, @"put-off-sheet");
    LBClick(planning.putOffPanel, @"submitPutOff");
    LBSpin();
    Service *cancelled = [LBServerObjects([Service class], [NSPredicate predicateWithFormat:@"id == %@", putOff]) firstObject];
    Service *again = cancelled.servicesAsRaisedAgainFrom.anyObject;
    LBCheck(@"put off: cancelled in the job at the server; raised again for a week on, planned, the user's, in no job",
            [cancelled.workState isEqual:LBWorkCancelled] && [again.workState isEqual:LBWorkPlanned] && !again.job && !window.attachedSheet
                && [again.plannedDate isEqual:[tomorrow dateByAddingTimeInterval:7 * 86400]] && [again.title isEqual:cancelled.title]
                && [again.assignee.email isEqual:controller.store.user.email],
            planning.lastError ?: [NSString stringWithFormat:@"%@ %@", cancelled.workState, again.workState]);
    if (!again) return;
    names = LBTasksOf(tasks, again, @[ @"Do the work" ]);
    LBCheck(@"its process: Do the work next", [names isEqualToArray:@[ @"Do the work" ]], names);
    LBCheck(@"the cancelled one's: nothing left to do", LBTasksOf(tasks, cancelled, @[]).count == 0, nil);
    [planning close];

    /* The two left changed at once, then cancelled at once. */
    [controller readAgain];
    LBMenuCommand(window, @selector(showWorkOrders:));
    LBSpin();
    maintenance.workOrderState = 0;
    NSPredicate *oil = [NSPredicate predicateWithFormat:@"title == 'Oil service'"];
    NSArray<Service *> *two = [maintenance.workOrders filteredArrayUsingPredicate:oil];
    LBCheck(@"two of them open", two.count == 2 && maintenance.ordersChangePanel, [maintenance.workOrders valueForKey:@"lbOrderTitle"]);
    [maintenance.workOrdersList setSelectedObjects:two];
    LBSpin();
    LBCheck(@"both chosen in the table", maintenance.workOrdersTable.numberOfSelectedRows == 2, @(maintenance.workOrdersTable.numberOfSelectedRows));
    LBClick(window, @"changeOrders");
    LBCheck(@"Change…: its sheet, nothing to apply yet", window.attachedSheet == maintenance.ordersChangePanel && !maintenance.ordersChange.canApply
                && !((NSButton *)LBControl(maintenance.ordersChangePanel.contentView, @"applyChange")).isEnabled,
            maintenance.ordersChange.summary);
    LBSnapshot(maintenance.ordersChangePanel, @"change-orders-sheet");
    LBClick(maintenance.ordersChangePanel, @"changesDate");
    LBClick(maintenance.ordersChangePanel, @"changesAssignee");
    NSDate *soon = [tomorrow dateByAddingTimeInterval:3 * 86400];
    maintenance.ordersChange.date = soon;
    LBChoose(maintenance.ordersChangePanel, @"changeAssignee", @"Nobody");
    LBCheck(@"a day, and nobody: said", maintenance.ordersChange.canApply && [maintenance.ordersChange.summary hasSuffix:@"assigned to nobody."],
            maintenance.ordersChange.summary);
    LBClick(maintenance.ordersChangePanel, @"applyChange");
    LBSpin();
    NSArray<Service *> *changed = LBServerObjects([Service class], [NSPredicate predicateWithFormat:@"id IN %@", [two valueForKey:@"id"]]);
    LBCheck(@"changed, both, at the server", changed.count == 2 && [changed[0].plannedDate isEqual:soon] && [changed[1].plannedDate isEqual:soon]
                && !changed[0].assignee && !changed[1].assignee && !window.attachedSheet,
            maintenance.lastRefusal ?: [changed valueForKey:@"plannedDate"]);
    two = [maintenance.workOrders filteredArrayUsingPredicate:oil];
    [maintenance.workOrdersList setSelectedObjects:two];
    LBClick(window, @"cancelOrders");
    LBSpin();
    changed = LBServerObjects([Service class], [NSPredicate predicateWithFormat:@"id IN %@", [two valueForKey:@"id"]]);
    LBCheck(@"Cancel Orders…: both cancelled at the server, listed open no longer",
            [[changed valueForKey:@"workState"] isEqualToArray:(@[ LBWorkCancelled, LBWorkCancelled ])]
                && [maintenance.workOrders filteredArrayUsingPredicate:oil].count == 0,
            maintenance.lastRefusal ?: [changed valueForKey:@"workState"]);
    for (Service *each in changed) LBCheck(@"nothing left to do of it", LBTasksOf(tasks, each, @[]).count == 0, each.id);
}

/* Work asked for, as its page shows it: New Request… on the Golf, turned
   down, asked again, and made a work order, its sheet filled in. */
static void LBRequestSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    LBMenuCommand(window, @selector(showRequests:));
    LBSpin();
    LBMaintenanceController *maintenance = controller.workspace.maintenance;
    LBCheck(@"Go > Requests: its page, loaded and connected, chosen in the sidebar", [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"requests"]
                && maintenance.requestsList && maintenance.requestsTable && maintenance.requestFilterControl && maintenance.requestPanel
                && maintenance.requestAssetChoices && controller.workspace.sidebar.selectedRow == LBSidebarRow(@"Requests"),
            maintenance.tabs.selectedTabViewItem.identifier);
    LBClick(window, @"newRequest");
    LBCheck(@"New Request…: its sheet, the form RequestWork, Normal", window.attachedSheet == maintenance.requestPanel
                && [maintenance.requestForm.session.form.name isEqual:@"RequestWork"] && [[maintenance.requestForm valueForKey:@"priority"] isEqual:@"Normal"],
            controller.lastError ?: maintenance.requestForm.session.form.name);
    if (window.attachedSheet != maintenance.requestPanel) return;
    LBClick(maintenance.requestPanel, @"chooseRequestAsset");
    for (LBPickerRow *row in maintenance.assetPicker.rows) row.chosen = [[row.object valueForKey:@"id"] isEqual:kept.id];
    LBClick(maintenance.assetPicker.panel, @"pickerChoose");
    LBClick(maintenance.requestPanel, @"createRequest");
    LBCheck(@"asked for nothing: refused", window.attachedSheet == maintenance.requestPanel && maintenance.lastRefusal.length, maintenance.lastRefusal);
    LBType(maintenance.requestPanel, @"requestTitle", @"Mirror cracked");
    LBChoose(maintenance.requestPanel, @"requestPriority", @"High");
    LBType(maintenance.requestPanel, @"requestNote", @"The left one");
    LBSnapshot(maintenance.requestPanel, @"new-request-sheet");
    WorkRequest *request = (WorkRequest *)maintenance.requestForm.object;
    LBClick(maintenance.requestPanel, @"createRequest");
    LBSpin();
    WorkRequest *there = LBServerOf(request);
    LBCheck(@"Ask: at the server, by the user; listed, chosen", !window.attachedSheet && [there.title isEqual:@"Mirror cracked"] && [there.priority isEqual:@"High"]
                && [there.note isEqual:@"The left one"] && [there.requestedBy.email isEqual:controller.store.user.email] && [there.vehicle.id isEqual:kept.id]
                && [maintenance.requestsList.selectedObjects isEqualToArray:@[ request ]] && maintenance.canDecideRequest && !maintenance.canAskAgain,
            maintenance.lastRefusal ?: there.title);
    LBSnapshot(window, @"requests");
    LBClick(window, @"turnDownRequest");
    LBSpin();
    LBCheck(@"Turn Down: at the server; open no longer", [LBServerOf(request) turnedDownOn] && maintenance.requests.count == 0, [maintenance.requests valueForKey:@"lbTitle"]);
    maintenance.requestFilter = 1;
    [maintenance.requestsList setSelectedObjects:@[ request ]];
    LBSpin();
    LBCheck(@"Answered: it, to ask again only", maintenance.canAskAgain && !maintenance.canDecideRequest && [request.lbStateText hasPrefix:@"Turned down"],
            request.lbStateText);
    LBClick(window, @"askAgain");
    LBSpin();
    maintenance.requestFilter = 0;
    [maintenance.requestsList setSelectedObjects:@[ request ]];
    LBSpin();
    LBCheck(@"Ask Again: open", ![LBServerOf(request) turnedDownOn] && maintenance.canDecideRequest, nil);
    LBClick(window, @"orderRequest");
    LBCheck(@"Make Work Order…: New Work Order's sheet, filled in", window.attachedSheet == maintenance.workOrderPanel
                && [[maintenance.raiseForm valueForKey:@"title"] isEqual:@"Mirror cracked"]
                && [[[maintenance.raiseForm valueForKey:@"vehicle"] id] isEqual:kept.id],
            [maintenance.raiseForm valueForKey:@"title"]);
    if (window.attachedSheet != maintenance.workOrderPanel) return;
    LBClick(maintenance.workOrderPanel, @"cancelWorkOrder");
    LBSpin();
    LBCheck(@"cancelled: the request open still", request.lb_isOpen && !controller.context.hasChanges && maintenance.canDecideRequest, request.lbStateText);
    LBClick(window, @"orderRequest");
    LBClick(maintenance.workOrderPanel, @"createWorkOrder");
    LBSpin();
    Service *order = [LBServerOf(request) service];
    LBWorkOrderWindowController *planning = (LBWorkOrderWindowController *)controller.workspace.shownScreen;
    LBCheck(@"created: the request's order at the server, a draft; its screen, Plan's sheet over it", [order.workState isEqual:LBWorkDraft]
                && [order.title isEqual:@"Mirror cracked"] && [planning isKindOfClass:[LBWorkOrderWindowController class]]
                && window.attachedSheet == planning.planPanel,
            controller.lastError ?: order.workState);
    if (![planning isKindOfClass:[LBWorkOrderWindowController class]]) return;
    planning.quiet = YES;
    /* Planned for today, the day it was asked for. */
    [planning.planForm setValue:LBLocalDay([NSDate date]) forKey:@"plannedDate"];
    LBChoose(planning.planPanel, @"planState", @"Planned");
    LBClick(planning.planPanel, @"submitPlan");
    LBCheck(@"planned for today: the server has it", [[(Service *)LBServerOf(order) workState] isEqual:LBWorkPlanned],
            planning.lastError);
    [planning close];
    LBMenuCommand(window, @selector(showRequests:));
    maintenance.requestFilter = 1;
    LBCheck(@"answered: ordered, planned", [maintenance.requests isEqualToArray:@[ request ]] && [request.lbStateText containsString:@"Planned"], request.lbStateText);
}

/* What an asset's class describes it by, on its page: none at first; Rated
   power added for every generator, the generator's 2.2 kW typed, saved. */
static void LBDetailSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    Asset *generator = controller.vehicles.selectedObjects.firstObject;
    [(NSTabView *)LBControl(window.contentView, @"tabs") selectTabViewItemWithIdentifier:@"vehicle"];
    LBSpin();
    LBCheck(@"the generator's page: its details, none yet", controller.assetDetailsList && controller.detailPanel && LBControl(window.contentView, @"detailsTable")
                && controller.assetDetails.count == 0,
            generator.vehicleName);
    LBClick(window, @"addDetail");
    LBCheck(@"Add Detail…: its sheet says for whom", window.attachedSheet == controller.detailPanel && [controller.detailIntro containsString:@"Generator"],
            controller.detailIntro);
    LBSnapshot(controller.detailPanel, @"add-detail-sheet");
    LBType(controller.detailPanel, @"detailName", @"Rated power");
    LBType(controller.detailPanel, @"detailUnit", @"kW");
    LBClick(controller.detailPanel, @"createDetail");
    LBSpin();
    LBCheck(@"added: its row, with no value", !window.attachedSheet && [controller.assetDetailsList.arrangedObjects count] == 1
                && [controller.assetDetails.firstObject.name isEqual:@"Rated power"],
            controller.lastError);
    LBAssetDetail *detail = [controller.assetDetailsList.arrangedObjects firstObject];
    detail.value = [NSDecimalNumber decimalNumberWithString:@"2.2"];
    LBSpin();
    LBSnapshot(window, @"asset-details");
    LBMenuCommand(window, @selector(save:));
    LBSpin();
    Asset *there = (Asset *)LBVehicleNamed(generator.vehicleName);
    LBRefreshAll(there.managedObjectContext);
    LBCheck(@"saved: the server's generator rated 2.2, in kW", [there.lb_details.firstObject.value compare:detail.value] == NSOrderedSame
                && [there.lb_details.firstObject.unit isEqual:@"kW"],
            controller.lastError ?: there.lb_details.firstObject.lbText);
}

/* The same work due on two generators: one job of it, each order raised
   from its own reminder. */
static void LBDueTogetherSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    LBAddAsset(window, @{ @"newAssetName": @"Yard Generator", @"newAssetKind": @"Generator", @"newAssetMake": @"Honda", @"newAssetModel": @"EU22i",
                          @"newAssetSerial": @"EAJJ-7654321", @"newAssetMeter": @"h", @"newAssetReading": @"5" });
    LBMenuCommand(window, @selector(showPreventiveMaintenance:));
    LBSpin();
    LBMaintenanceController *maintenance = controller.workspace.maintenance;
    LBClick(window, @"dueTogether");
    LBCheck(@"nothing due: said, no picker", !maintenance.duePicker && !window.attachedSheet, nil);
    NSManagedObjectContext *server = LBServerContext();
    LBRefreshAll(server);
    PlanTask *plan = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([PlanTask class]) inManagedObjectContext:server];
    plan.id = [NSUUID UUID];
    plan.stockItem = ((Asset *)LBVehicleNamed(@"Yard Generator")).stockUnit.stockItem;
    plan.task = @"Oil service";
    plan.duration = 12;
    NSError *error = nil;
    LBCheck(@"the maker's plan: an oil service every 12 months", LBServerSaved(&error), error);
    [controller.store syncAndWait:NULL];
    [controller readAgain];
    LBSpin();
    NSArray<Schedule *> *both = [maintenance.schedules filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"task == 'Oil service'"]];
    for (Schedule *schedule in both) {
        [schedule.lb_openReminder lb_rescheduleToDate:LBLocalDay([NSDate dateWithTimeIntervalSinceNow:5 * 86400]) mileage:nil unit:nil note:nil
                                                   by:controller.store.user at:[NSDate date] error:&error];
    }
    LBCheck(@"both due in five days", both.count == 2 && [controller.store save:&error], error ?: [maintenance.schedules valueForKey:@"task"]);
    LBClick(window, @"dueTogether");
    LBCheck(@"New Job from Due…: a picker, the service on 2 assets, ticked", maintenance.duePicker.rows.count == 1
                && [maintenance.duePicker.rows[0].column0 isEqual:@"Oil service"] && [maintenance.duePicker.rows[0].column2 isEqual:@"2 assets"]
                && maintenance.duePicker.chosenObjects.count == 1,
            controller.lastError ?: [maintenance.duePicker.rows valueForKey:@"column0"]);
    if (!maintenance.duePicker) return;
    LBSnapshot(maintenance.duePicker.panel, @"due-together");
    LBClick(maintenance.duePicker.panel, @"pickerChoose");
    LBSpin();
    LBCheck(@"then New Job's sheet, filled in: its title, its assets, preventive", window.attachedSheet == maintenance.jobPanel
                && [[maintenance.jobForm valueForKey:@"title"] isEqual:@"Oil service"] && maintenance.jobAssets.count == 2
                && [[[maintenance.jobForm valueForKey:@"maintenanceType"] name] isEqual:LBPreventivePredetermined],
            [maintenance.jobForm valueForKey:@"title"]);
    if (window.attachedSheet != maintenance.jobPanel) return;
    Job *job = (Job *)maintenance.jobForm.object;
    LBClick(maintenance.jobPanel, @"createJob");
    LBSpin();
    NSArray<Service *> *orders = LBServerObjects([Service class], [NSPredicate predicateWithFormat:@"job.id == %@", job.id]);
    BOOL raised = orders.count == 2;
    for (Service *order in orders) raised = raised && order.raisedFrom && order.raisedFrom.vehicle == order.vehicle && [[order.serviceItems.anyObject task] isEqual:@"Oil service"];
    LBCheck(@"the job at the server: an order of each, raised from its reminder, the service its task", raised, maintenance.lastRefusal ?: orders);
    LBJobWindowController *screen = (LBJobWindowController *)controller.workspace.shownScreen;
    if (![screen isKindOfClass:[LBJobWindowController class]]) return;
    screen.quiet = YES;
    [screen dismissForm:nil];
    [screen close];
}

/* The maintenance pages (Maintenance.xib), as a CMMS shows them: the
   sidebar's Maintenance (no asset's row); Assets lists the Golf, Open shows
   its page with Assets chosen, Back comes back; New Work Order… of the
   Golf, created a draft, its screen shown with Plan's sheet, planned for
   tomorrow; listed open in Work Orders, searched, its row in the
   inspector; on the Calendar on its day; the Assets pop-up narrowing the
   lists to the Golf and back to all; Preventive Maintenance and
   Indicators shown. */
static void LBMaintenanceSteps(LBMainWindowController *controller, Vehicle *kept) {
    NSWindow *window = controller.window;
    LBWorkspace *workspace = controller.workspace;
    NSFetchRequest *mine = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([Vehicle class])];
    mine.predicate = [NSPredicate predicateWithFormat:@"id == %@", kept.id];
    Vehicle *golf = [[controller.context executeFetchRequest:mine error:NULL] firstObject];
    LBCheck(@"the Golf, in the window's context", golf != nil, kept.id);
    if (!golf) return;
    [workspace reloadSidebar];
    LBSpin();
    NSArray *pages = @[ @"Assets", @"Work Orders", @"Preventive Maintenance", @"Calendar", @"Indicators" ];
    NSMutableArray *missing = [NSMutableArray array];
    for (NSString *page in pages) if (LBSidebarRow(page) < 0) [missing addObject:page];
    LBCheck(@"the sidebar's Maintenance: its five pages, no asset's row", missing.count == 0 && LBSidebarRow(@"Maintenance") >= 0
                && LBSidebarRow(golf.lbTitle) < 0,
            missing);
    NSInteger row = LBSidebarRow(@"Assets");
    if (row < 0) return;
    /* The Golf's page is shown, Assets chosen for it: Assets clicked. */
    LBCheck(@"the Golf's page shown, Assets chosen in the sidebar", workspace.shownScreen == nil && workspace.sidebar.selectedRow == row,
            workspace.shownScreen);
    [workspace goToRow:row];
    LBSpin();
    LBMaintenanceController *maintenance = workspace.maintenance;
    LBCheck(@"Assets shown (Maintenance.xib loaded, connected): its lists, pop-ups, calendar, indicators' area and sheet",
            workspace.shownScreen == maintenance && [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"assets"] && maintenance.assetsTable
                && maintenance.workOrdersTable && maintenance.schedulesTable && maintenance.workOrderStateControl
                && maintenance.calendar.calendarView && maintenance.indicatorsArea && maintenance.workOrderPanel
                && maintenance.assetsTable.dataSource == nil && [maintenance.assetsList.arrangedObjects containsObject:golf],
            ([NSString stringWithFormat:@"shown %@, row %ld of %ld, tab %@, loaded %d, rows %@", workspace.shownScreen,
                                        (long)workspace.sidebar.selectedRow, (long)row, maintenance.tabs.selectedTabViewItem.identifier,
                                        maintenance.isViewLoaded, [maintenance.assetRows valueForKey:@"vehicleName"]]));

    /* An asset opened: its page, Assets still chosen; Back to the list. */
    maintenance.assetsList.selectedObjects = @[ golf ];
    LBSpin();
    LBClick(window, @"openAsset");
    LBCheck(@"Open: the Golf's page, Assets chosen in the sidebar", workspace.shownScreen == nil && controller.chosenVehicle == golf
                && workspace.sidebar.selectedRow == LBSidebarRow(@"Assets"),
            workspace.shownScreen);
    LBMenuCommand(window, @selector(goBack:));
    LBCheck(@"Back: the assets again", workspace.shownScreen == maintenance, workspace.shownScreen);

    /* New Work Order…, as File > New Work Order… asks for it. */
    LBMenuCommand(window, @selector(newWorkOrder:));
    LBSpin();
    LBCheck(@"File > New Work Order…: Work Orders shown, its sheet the form RaiseWorkOrder, of the Golf, corrective deferred",
            [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"workOrders"] && window.attachedSheet == maintenance.workOrderPanel
                && [maintenance.raiseForm.session.form.name isEqual:@"RaiseWorkOrder"] && [maintenance.raiseForm valueForKey:@"vehicle"] == golf
                && [[[maintenance.raiseForm valueForKey:@"maintenanceType"] name] isEqual:LBCorrectiveDeferred]
                && [maintenance.raiseAssetChoices.arrangedObjects containsObject:golf],
            [[maintenance.raiseForm valueForKey:@"vehicle"] vehicleName]);
    [maintenance reload];
    LBCheck(@"the draft the sheet is making not listed before Create",
            maintenance.raiseForm.object && ![maintenance.workOrders containsObject:maintenance.raiseForm.object]
                && ![maintenance.workOrdersList.arrangedObjects containsObject:maintenance.raiseForm.object],
            [maintenance.workOrders valueForKey:@"title"]);
    /* Its asset's Choose…: the picker of one, the Golf ticked. */
    LBClick(maintenance.workOrderPanel, @"chooseOrderAsset");
    LBCheck(@"the asset's Choose…: a picker of the form's choices, the Golf ticked",
            maintenance.assetPicker && [[maintenance.assetPicker chosenObjects] isEqualToArray:@[ golf ]], [maintenance.assetPicker chosenObjects]);
    LBClick(maintenance.assetPicker.panel, @"pickerChoose");
    LBType(maintenance.workOrderPanel, @"orderTitle", @"Wipers smear");
    LBClick(maintenance.workOrderPanel, @"createWorkOrder");
    LBSpin();
    Service *order = nil;
    for (Service *each in [LBMaintenance workOrdersOfAssets:@[ golf ] filter:LBWorkOrdersAll]) {
        if ([each.title isEqual:@"Wipers smear"]) order = each;
    }
    Service *there = order ? LBServerOf(order) : nil;
    LBWorkOrderWindowController *planning = (LBWorkOrderWindowController *)workspace.shownScreen;
    LBCheck(@"Create: a draft at the server; its screen shown, Plan's sheet over it", [there.workState isEqual:LBWorkDraft]
                && [planning isKindOfClass:[LBWorkOrderWindowController class]] && planning.service.id && [planning.service.id isEqual:order.id]
                && window.attachedSheet == planning.planPanel,
            controller.lastError ?: there.workState);
    if (![planning isKindOfClass:[LBWorkOrderWindowController class]] || window.attachedSheet != planning.planPanel) return;
    planning.quiet = YES;
    NSDate *tomorrow = LBDayIn([NSDate dateWithTimeIntervalSinceNow:86400], nil);
    [planning.planForm setValue:tomorrow forKey:@"plannedDate"];
    LBChoose(planning.planPanel, @"planAssignee", controller.store.user.lbTitle);
    LBChoose(planning.planPanel, @"planState", @"Planned");
    LBClick(planning.planPanel, @"submitPlan");
    there = LBServerOf(order);
    LBCheck(@"planned for tomorrow, at the server", [there.workState isEqual:@"Planned"] && there.plannedDate && !window.attachedSheet,
            planning.lastError ?: there.workState);
    [planning close];
    [controller readAgain];
    LBMenuCommand(window, @selector(showWorkOrders:));
    LBSpin();
    order = [[maintenance.workOrders filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"id == %@", order.id]] firstObject];
    LBCheck(@"Go > Work Orders: it listed open, planned, assigned", workspace.shownScreen == maintenance && order
                && [order.lbStateText isEqual:@"Planned"] && order.lbPlannedText.length && [order.lbAssigneeText isEqual:controller.store.user.lbTitle],
            [maintenance.workOrders valueForKey:@"lbOrderTitle"]);
    maintenance.workOrderState = 1;
    LBCheck(@"Done: not listed", ![maintenance.workOrders containsObject:order], nil);
    maintenance.workOrderState = 0;
    NSSearchField *search = (NSSearchField *)LBControl(window.contentView, @"workOrderSearch");
    search.stringValue = @"wipers";
    [maintenance search:search];
    BOOL found = [maintenance.workOrdersList.arrangedObjects isEqualToArray:@[ order ]];
    search.stringValue = @"zzz";
    [maintenance search:search];
    BOOL none = [maintenance.workOrdersList.arrangedObjects count] == 0;
    search.stringValue = @"";
    [maintenance search:search];
    LBCheck(@"searched: \"wipers\" finds it alone, \"zzz\" nothing", found && none, nil);
    maintenance.workOrdersList.selectedObjects = @[ order ];
    LBSpin();
    NSTextField *said = (NSTextField *)LBControl(workspace.inspectorPane, @"rowworkOrdersTable0");
    LBCheck(@"its row in the inspector: Wipers smear", [said.stringValue isEqual:@"Wipers smear"], said.stringValue);

    /* The Assets field's Choose…: the picker over the window, every asset
       listed with a box to tick; searched, the Golf ticked, Choose. */
    LBClick(window, @"workOrderAssetFilterChoose");
    LBPicker *picker = maintenance.assetPicker;
    LBPickerRow *golfRow = nil;
    for (LBPickerRow *row in picker.rows) if (row.object == golf) golfRow = row;
    LBCheck(@"Choose…: the picker (Picker.xib loaded, connected) over the window, the Golf listed, its kind and state said",
            picker && window.attachedSheet == picker.panel && picker.table && picker.list && picker.searchField && picker.scopeButton
                && picker.scopeLabel && [picker.scopeButton isHidden] && golfRow
                && [golfRow.column1 isEqual:golf.lbKindText] && [golfRow.column3 isEqual:@"In service"]
                && [[picker.table tableColumnWithIdentifier:@"column0"].headerCell.stringValue isEqual:@"Asset"],
            [picker.rows valueForKey:@"column0"]);
    if (!picker || !golfRow) return;
    picker.searchField.stringValue = [golf.lbTitle substringToIndex:3];
    [picker search:picker.searchField];
    BOOL searched = [picker.list.arrangedObjects containsObject:golfRow];
    golfRow.chosen = YES;
    [picker rowTicked:nil];
    LBCheck(@"searched, the Golf ticked: 1 selected", searched && [picker.countText isEqual:@"1 selected"], picker.countText);
    /* LB_SCREENSHOT=file.png: the picker, beside it (macOS). */
    if (getenv("LB_SCREENSHOT")) {
        picker.searchField.stringValue = @"";
        [picker search:picker.searchField];
        LBSpin();
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-picker.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
    LBClick(picker.panel, @"pickerChoose");
    LBCheck(@"Choose: the Golf chosen, the field says so, the lists and the calendar of it alone",
            !window.attachedSheet && [maintenance.chosenAssets isEqualToArray:@[ golf ]] && [maintenance.chosenAssetsText isEqual:golf.lbTitle]
                && [maintenance.calendar.assets isEqualToArray:@[ golf ]] && [maintenance.workOrders containsObject:order],
            maintenance.chosenAssetsText);
    LBClick(window, @"workOrderAssetFilterChoose");
    picker = maintenance.assetPicker;
    LBCheck(@"chosen again: the Golf ticked", [[picker chosenObjects] isEqualToArray:@[ golf ]], [picker chosenObjects]);
    LBClick(picker.panel, @"pickerClear");
    LBClick(picker.panel, @"pickerChoose");
    LBCheck(@"Clear, Choose: all again", !maintenance.chosenAssets && [maintenance.chosenAssetsText isEqual:@"All assets"],
            maintenance.chosenAssetsText);

    /* The calendar: the work order on its day. */
    LBMenuCommand(window, @selector(showMaintenanceCalendar:));
    LBSpin();
    NSArray<LBCalendarEntry *> *entries = [LBCalendar entriesOfVehicles:maintenance.calendar.assets from:LBDay([NSDate date])
                                                                    to:[tomorrow dateByAddingTimeInterval:2 * 86400] asOf:[NSDate date]];
    LBCalendarEntry *planned = nil;
    for (LBCalendarEntry *entry in entries) if (entry.object == order) planned = entry;
    LBCheck(@"Go > Maintenance Calendar: the work order on its planned day", [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"calendar"]
                && planned.kind == LBCalendarWorkOrder && [planned.day isEqual:LBDay(order.plannedDate)] && [planned.title isEqual:@"Wipers smear"],
            [entries valueForKey:@"title"]);
    /* Its row in the list beneath, Open: the work order's screen. */
    LBCalendarEntry *listed = nil;
    for (int month = 0; month < 2 && !listed; month++) {
        for (LBCalendarEntry *entry in maintenance.calendarEntriesList.arrangedObjects) if (entry.object == order) listed = entry;
        if (!listed) [maintenance.calendar next:nil];
        LBSpin();
    }
    if (listed) maintenance.calendarEntriesList.selectedObjects = @[ listed ];
    LBSpin();
    LBClick(window, @"openCalendarEntry");
    LBSpin();
    LBWorkOrderWindowController *opened = (LBWorkOrderWindowController *)workspace.shownScreen;
    LBCheck(@"the work order's row chosen, Open: its screen", listed && [opened isKindOfClass:[LBWorkOrderWindowController class]]
                && [opened.service.id isEqual:order.id],
            [maintenance.calendar.listed valueForKey:@"title"]);
    /* A schedule of the Golf's, every month: its reminder's row, opened
       with a double click: the Golf's reminders, the schedule and the
       reminder chosen. */
    [workspace showAsset:golf];
    NSTabView *assetTabs = (NSTabView *)LBControl(window.contentView, @"tabs");
    [assetTabs selectTabViewItemWithIdentifier:@"reminders"];
    LBSpin();
    LBRemindersController *remindersTab = controller.remindersController;
    LBClick(window, @"newSchedule");
    LBType(window, @"scheduleTask", @"Wiper check");
    LBType(window, @"scheduleMonths", @"1");
    LBClick(window, @"scheduleSave");
    LBSpin();
    Schedule *monthly = nil;
    for (Schedule *each in remindersTab.schedules.arrangedObjects) if ([each.task isEqual:@"Wiper check"]) monthly = each;
    LBMenuCommand(window, @selector(showMaintenanceCalendar:));
    LBSpin();
    [maintenance.calendar today:nil];
    LBCalendarEntry *due = nil;
    for (int month = 0; month < 3 && !due; month++) {
        for (LBCalendarEntry *entry in maintenance.calendarEntriesList.arrangedObjects) {
            if (monthly && entry.schedule == monthly && [entry.object isKindOfClass:[Reminder class]]) due = entry;
        }
        if (!due) [maintenance.calendar next:nil];
        LBSpin();
    }
    if (due) maintenance.calendarEntriesList.selectedObjects = @[ due ];
    LBSpin();
    [maintenance.calendarEntriesTable sendAction:maintenance.calendarEntriesTable.doubleAction to:maintenance.calendarEntriesTable.target];
    LBSpin();
    LBCheck(@"a reminder's row, double-clicked: its asset's reminders, its schedule and itself chosen",
            monthly && due && workspace.shownScreen == nil && controller.chosenVehicle == golf
                && [assetTabs.selectedTabViewItem.identifier isEqual:@"reminders"]
                && [remindersTab.schedules.selectedObjects isEqualToArray:@[ monthly ]]
                && [remindersTab.reminders.selectedObjects isEqualToArray:@[ due.object ]],
            monthly ? (due ? remindersTab.schedules.selectedObjects : maintenance.calendarEntriesList.arrangedObjects)
                    : remindersTab.schedules.arrangedObjects);
    [workspace showMaintenanceTab:@"calendar"];
    LBSpin();
    LBMenuCommand(window, @selector(showPreventiveMaintenance:));
    LBCheck(@"Go > Preventive Maintenance: the schedules in force", [maintenance.tabs.selectedTabViewItem.identifier isEqual:@"preventive"]
                && [maintenance.schedules isEqualToArray:[LBMaintenance schedulesOfAssets:controller.vehicles.arrangedObjects]],
            [maintenance.schedules valueForKey:@"lbWork"]);
    LBMenuCommand(window, @selector(showIndicators:));
    LBSpin();
    LBCheck(@"Go > Indicators: the Maintenance report", maintenance.indicators.report != nil, nil);
    /* LB_SCREENSHOT=file.png: the work orders, beside it (macOS). */
    if (getenv("LB_SCREENSHOT")) {
        [workspace showMaintenanceTab:@"workOrders"];
        LBSpin();
        NSString *path = [[@(getenv("LB_SCREENSHOT")) stringByDeletingPathExtension] stringByAppendingString:@"-work-orders.png"];
        system([NSString stringWithFormat:@"screencapture -x -o -l %ld '%@'", (long)window.windowNumber, path].UTF8String);
    }
}

/* LB_STEPS=timing (with LB_TIMING=1): MainTrack's bicycles imported, then
   each vehicle opened from Maintenance > Assets as a double click opens
   it, twice over, and how long each took to the window settled, as
   LBTiming.h writes it. */
static void LBTimingSteps(LBMainWindowController *controller) {
    LBMainTrackSteps(controller);
    LBSpin();
    LBWorkspace *workspace = controller.workspace;
    NSInteger count = (NSInteger)[controller.vehicles.arrangedObjects count];
    LBTimingNote(@"vehicles: %ld", (long)count);
    for (int pass = 0; pass < 2; pass++) {
        for (NSInteger row = 0; row < count; row++) {
            Asset *asset = [controller.vehicles.arrangedObjects objectAtIndex:(NSUInteger)row];
            LBTimingNote(@"--- open row %ld, %@", (long)row, asset.vehicleName);
            [workspace showMaintenanceTab:@"assets"];
            LBMaintenanceController *maintenance = workspace.maintenance;
            LBTimed(@"opened, drawn and settled", ^{
                maintenance.assetsList.selectedObjects = @[ asset ];
                [maintenance openChosen:nil];
                [controller.window displayIfNeeded];
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
            });
        }
    }
}

/* The menu bar as the HIG (2014) has it: its menus in order, each with its
   expected items; Go > Stock then Go > Back, and View > Hide Sidebar, as a
   user chooses them. */
static void LBMenuSteps(LBMainWindowController *controller) {
    NSWindow *window = controller.window;
    NSArray *titles = [NSApp.mainMenu.itemArray valueForKey:@"title"];
    NSArray *expected = @[ @"File", @"Edit", @"View", @"Go", @"Window", @"Help" ];
    NSUInteger at = 0;
    for (NSString *title in titles) {
        if (at < expected.count && [title isEqualToString:expected[at]]) at++;
    }
    LBCheck(@"the menus: File, Edit, View, Go, Window, Help, in that order", at == expected.count, titles);
    NSDictionary<NSString *, NSArray<NSString *> *> *items = @{
        @"File": @[ @"newAsset:", @"newWorkOrder:", @"newCatalog:", @"performClose:", @"save:", @"revertChanges:" ],
        @"Edit": @[ @"undo:", @"redo:", @"cut:", @"copy:", @"paste:", @"delete:", @"selectAll:", @"findInScreen:" ],
        @"View": @[ @"toggleToolbarShown:", @"runToolbarCustomizationPalette:", @"toggleSidebarPane:", @"toggleInspectorPane:",
                    @"toggleFullScreen:" ],
        @"Go": @[ @"goBack:", @"goForward:", @"showLogbook:", @"showAssets:", @"showLocations:", @"showRequests:", @"showWorkOrders:",
                  @"showPreventiveMaintenance:", @"showMaintenanceCalendar:", @"showCrews:", @"showIndicators:", @"showStock:", @"showTasks:", @"showExpenseKinds:", @"showChecklists:",
                  @"showExchangeRates:" ],
        @"Window": @[ @"performMiniaturize:", @"performZoom:", @"arrangeInFront:" ],
        @"Help": @[ @"showHelp:" ],
    };
    for (NSString *menu in items) {
        NSMutableArray *missing = [items[menu] mutableCopy];
        for (NSMenuItem *item in [NSApp.mainMenu itemWithTitle:menu].submenu.itemArray) {
            if (item.action) [missing removeObject:NSStringFromSelector(item.action)];
        }
        LBCheck([NSString stringWithFormat:@"%@ has its items", menu], missing.count == 0, missing);
    }
    NSMenu *appMenu = [NSApp.mainMenu itemAtIndex:0].submenu;
    NSMutableArray *names = [NSMutableArray array];
    for (NSMenuItem *item in appMenu.itemArray) if (item.action) [names addObject:NSStringFromSelector(item.action)];
    LBCheck(@"the app menu: Hide Others and Show All, no lists in it", [names containsObject:@"hideOtherApplications:"]
                && [names containsObject:@"unhideAllApplications:"] && ![names containsObject:@"showExpenseKinds:"],
            names);
    /* Go > Stock, then Go > Back: the logbook's page again. */
    LBWorkspace *workspace = controller.workspace;
    [workspace showLogbook];
    LBMenuCommand(window, @selector(showStock:));
    LBCheck(@"Go > Stock: the stock's screen shown", workspace.shownScreen == workspace.stock, workspace.shownScreen);
    LBMenuCommand(window, @selector(goBack:));
    LBCheck(@"Go > Back: the logbook's page again", workspace.shownScreen == nil, workspace.shownScreen);
    /* View > Hide Sidebar, then Show Sidebar: the item says which. */
    NSMenuItem *toggle = nil;
    for (NSMenuItem *item in [NSApp.mainMenu itemWithTitle:@"View"].submenu.itemArray) {
        if (item.action && LBSameSelector(item.action, @selector(toggleSidebarPane:))) toggle = item;
    }
    [controller validateMenuItem:toggle];
    BOOL shown = [workspace.paneSplit isPaneVisible:LBSidebarPane];
    LBCheck(@"View: Hide Sidebar while it is shown", shown && [toggle.title isEqualToString:@"Hide Sidebar"], toggle.title);
    LBMenuCommand(window, @selector(toggleSidebarPane:));
    [controller validateMenuItem:toggle];
    LBCheck(@"View > Hide Sidebar: hidden, the item Show Sidebar", ![workspace.paneSplit isPaneVisible:LBSidebarPane]
                && [toggle.title isEqualToString:@"Show Sidebar"], toggle.title);
    LBMenuCommand(window, @selector(toggleSidebarPane:));
    LBCheck(@"View > Show Sidebar: shown again", [workspace.paneSplit isPaneVisible:LBSidebarPane], nil);
}


#pragma mark The suites

/* The app's controller (MainMenu.xib's), made once, the menu bar with it. */
static LBAppController *LBApp;

/* A setting in the argument domain, as an app's argument is, whatever the
   run (LBSetDefault keeps it there only once a run has begun). */
static void LBSetDefaultForRun(NSString *key, NSString *value) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *run = [[defaults volatileDomainForName:NSArgumentDomain] mutableCopy] ?: [NSMutableDictionary dictionary];
    run[key] = value;
    [defaults removeVolatileDomainForName:NSArgumentDomain];
    [defaults setVolatileDomain:run forName:NSArgumentDomain];
}

/* A server of the test's own: a temporary store, on a port of its own, on
   loopback; LB_SERVER its path (Tests/app-check.sh), LB_SERVER_ARGS more
   of its settings (Tests/signed-in-check.sh's sign-in). A port taken by
   another, another tried. nil, and why in *why, where none started. */
static NSTask *LBStartServer(NSURL **root, NSString **why) {
    NSDictionary *environment = [NSProcessInfo processInfo].environment;
    NSString *server = environment[@"LB_SERVER"];
    if (!server.length) {
        *why = @"no server to start (LB_SERVER): Tests/app-check.sh names one";
        return nil;
    }
    NSArray *more = [[environment[@"LB_SERVER_ARGS"] ?: @"" componentsSeparatedByString:@" "]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    for (int attempt = 0; attempt < 8; attempt++) {
        /* A port of the clock's and the process's (random() is not every
           platform's: MinGW's has none). */
        unsigned long long now = (unsigned long long)([NSDate date].timeIntervalSince1970 * 1000000);
        NSUInteger port = 20000 + (NSUInteger)((now + (unsigned long long)[NSProcessInfo processInfo].processIdentifier * 7919
                                                + (unsigned long long)attempt * 104729) % 40000);
        NSString *log = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                                    [NSString stringWithFormat:@"lb-app-server-%@.log", [NSProcessInfo processInfo].globallyUniqueString]];
        [[NSFileManager defaultManager] createFileAtPath:log contents:nil attributes:nil];
        NSTask *task = [[NSTask alloc] init];
        task.launchPath = server;
        task.arguments = [@[ @"-StoreURL", @"Temporary", @"-Port", [NSString stringWithFormat:@"%lu", (unsigned long)port], @"-Localhost", @"YES",
                             @"-AccessLog", @"NO" ] arrayByAddingObjectsFromArray:more];
        task.standardOutput = [NSFileHandle fileHandleForWritingAtPath:log];
        task.standardError = task.standardOutput;
        [task launch];
        NSString *listening = [NSString stringWithFormat:@"on port %lu", (unsigned long)port];
        /* Up to a minute: a CI runner can be slow to start it. */
        for (int i = 0; i < 600 && task.isRunning; i++) {
            NSString *said = [NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:NULL];
            if ([said containsString:listening] && [said containsString:@"OData at"]) {
                *root = [NSURL URLWithString:[NSString stringWithFormat:@"http://127.0.0.1:%lu/odata/", (unsigned long)port]];
                return task;
            }
            [NSThread sleepForTimeInterval:0.1];
        }
        NSString *said = [NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:NULL];
        if (task.isRunning) [task terminate];
        *why = [NSString stringWithFormat:@"the server did not start on port %lu: %@", (unsigned long)port, said];
    }
    return nil;
}

/* The app's suites' base: the app as it runs, in the test's process
   (ORMKit's way: its sources compiled into the bundle, its nibs and
   resources the bundle's). MainMenu.xib once, its menu bar and the app's
   controller; then each test a logbook of its own: a server of its own
   (LB_SERVICE_ROOT's instead, where it names one: Tests/pictures.sh's,
   filled), connected to as the app connects in a run that keeps nothing
   (LBRun.h), as the user +user names, its window shown. */
@interface LBAppTestCase : LBTestCase
@property (nonatomic, readonly) LBMainWindowController *controller;
// The user each test connects as (a server that asks no one takes the
// email as the user's).
+ (NSString *)user;
@end

@implementation LBAppTestCase {
    NSTask *_server;
    LBMainWindowController *_controller;
}

+ (NSString *)user {
    NSString *named = [NSProcessInfo processInfo].environment[@"LB_TEST_USER"];
    return named.length ? named : @"self-test@example.org";
}

+ (void)setUp {
    [super setUp];
    if (LBApp) return;
    /* The app's settings for the run (LB_APP_DEFAULTS, -Key Value ...), as
       its arguments would be: before it starts, as a theme is read then. */
    NSArray *words = [[[NSProcessInfo processInfo].environment[@"LB_APP_DEFAULTS"] ?: @"" componentsSeparatedByString:@" "]
        filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    for (NSUInteger i = 0; i + 1 < words.count; i += 2) {
        if ([words[i] hasPrefix:@"-"]) LBSetDefaultForRun([words[i] substringFromIndex:1], words[i + 1]);
    }
#ifndef GNUSTEP
    if (!LBShowsWindows()) LBHideWindows();
#endif
    [NSApplication sharedApplication];
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"MainMenu" bundle:[NSBundle bundleForClass:[LBAppController class]]];
    NSArray *objects = nil;
    if (![nib instantiateWithOwner:NSApp topLevelObjects:&objects]) {
        [NSException raise:NSInternalInconsistencyException format:@"MainMenu.xib did not load from %@", [NSBundle bundleForClass:[LBAppController class]]];
    }
    for (id object in objects) {
        if ([object isKindOfClass:[NSMenu class]]) [NSApp setMainMenu:object];
        if ([object isKindOfClass:[LBAppController class]]) LBApp = object;
    }
    if (!LBApp) [NSException raise:NSInternalInconsistencyException format:@"MainMenu.xib has no app controller"];
    NSApp.delegate = LBApp;
#ifndef GNUSTEP
    [NSApp setActivationPolicy:LBShowsWindows() ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory];
#endif
}

- (LBMainWindowController *)controller {
    return _controller;
}

- (void)setUp {
    [super setUp];
    NSURL *root = [LBTestCase serviceRoot];
    NSString *why = nil;
    if (!root) {
        _server = LBStartServer(&root, &why);
        if (!_server) [NSException raise:NSInternalInconsistencyException format:@"%@", why];
    }
    LBRunBegin(root);
    if (![[NSProcessInfo processInfo].environment[@"LB_SIGN_IN_TOKENS"] length]) LBSetDefault(@"LBUser", [[self class] user]);
    LBServerSide = nil;
    __block LBMainWindowController *opened = nil;
    __block NSError *failed = nil;
    id onOpen = [[NSNotificationCenter defaultCenter] addObserverForName:LBLogbookDidOpenNotification object:nil queue:nil
                                                              usingBlock:^(NSNotification *note) { opened = note.object; }];
    id onFail = [[NSNotificationCenter defaultCenter] addObserverForName:LBLogbookDidNotOpenNotification object:nil queue:nil
                                                              usingBlock:^(NSNotification *note) { failed = note.userInfo[LBRunErrorKey]; }];
    [LBApp applicationDidFinishLaunching:[NSNotification notificationWithName:NSApplicationDidFinishLaunchingNotification object:NSApp]];
    for (int i = 0; i < 300 && !opened && !failed; i++) LBSpin();
    [[NSNotificationCenter defaultCenter] removeObserver:onOpen];
    [[NSNotificationCenter defaultCenter] removeObserver:onFail];
    if (!opened) [NSException raise:NSInternalInconsistencyException format:@"the logbook did not open: %@", failed ?: @"not in a minute"];
    _controller = opened;
    LBAppStore = opened.store;
    opened.quiet = YES;
#ifdef GNUSTEP
    [NSApp activateIgnoringOtherApps:YES];
#else
    if (LBShowsWindows()) [NSApp activateIgnoringOtherApps:YES];
#endif
    [opened.window makeKeyAndOrderFront:nil];
    /* The forms are in the inspector: shown, whatever layout was saved. */
    [opened.workspace.paneSplit setPane:LBInspectorPane visible:YES];
    LBSpin();
}

- (void)tearDown {
    for (NSWindow *window in NSApp.windows) {
        if (window.attachedSheet) [window endSheet:window.attachedSheet];
    }
    [_controller.context rollback];
    [LBApp closeLogbook];
    _controller = nil;
    LBAppStore = nil;
    LBServerSide = nil;
    if (_server.isRunning) {
        [_server terminate];
        [_server waitUntilExit];
    }
    _server = nil;
    [super tearDown];
}

/* The Golf, added as a user adds it (New Asset…), chosen: the server's. */
- (Vehicle *)addGolf {
    LBAddAsset(self.controller.window, @{ @"newAssetName": @"Family Golf", @"newAssetMake": @"Volkswagen", @"newAssetModel": @"Golf VII",
                                          @"newAssetYear": @"2016", @"newAssetFuel": @"Petrol" });
    Vehicle *kept = LBVehicleNamed(@"Family Golf");
    if (!kept) [NSException raise:NSInternalInconsistencyException format:@"no Golf to begin with"];
    return kept;
}

@end

/* The logbook's window, as its user works in it. Each test from a logbook
   of its own, what it needs made first as a user makes it. */
@interface LBLogbookAppTests : LBAppTestCase
@end

@implementation LBLogbookAppTests

#ifndef GNUSTEP
/* An alert about the window: a sheet on it, its answer waited for; then
   gone, the window free for the next. */
- (void)testAlertIsASheet {
    NSWindow *window = self.controller.window;
    for (NSNumber *button in @[ @1, @0 ]) {
        NSAlert *alert = LBSaveChangesAlert(@"the Golf");
        __block BOOL attached = NO;
        NSTimer *answer = [NSTimer timerWithTimeInterval:0.5 repeats:NO block:^(NSTimer *timer) {
            attached = window.attachedSheet != nil && window.attachedSheet == alert.window;
            [alert.buttons[button.unsignedIntegerValue] performClick:nil];
        }];
        [[NSRunLoop currentRunLoop] addTimer:answer forMode:NSModalPanelRunLoopMode];
        [[NSRunLoop currentRunLoop] addTimer:answer forMode:NSDefaultRunLoopMode];
        NSModalResponse said = LBAskInSheet(alert, window);
        LBCheck(@"the alert, a sheet on the window", attached, window.attachedSheet);
        LBCheck(@"its answer: the button clicked", said == NSAlertFirstButtonReturn + button.integerValue, @(said));
        LBSpin();
        LBCheck(@"the sheet gone", !window.attachedSheet && ![(NSWindow *)alert.window isVisible] && !NSApp.modalWindow, window.attachedSheet);
    }
}
#endif

- (void)testSidebar {
    NSOutlineView *sidebar = (NSOutlineView *)LBControl(self.controller.window.contentView, @"sidebar");
    LBCheck(@"the sidebar's delegate and data source the workspace (MainWindow.xib), for its rows and LB_TIMING's clicks",
            sidebar && sidebar.delegate == (id)self.controller.workspace && sidebar.dataSource == (id)self.controller.workspace, sidebar.delegate);
    LBCheck(@"the window", self.controller.window.isVisible, nil);
}

- (void)testMenus {
    LBMenuSteps(self.controller);
}

- (void)testAddingAnAsset {
    LBAddingSteps(self.controller);
}

- (void)testSharing {
    LBSharingSteps(self.controller, [self addGolf]);
}

- (void)testRecords {
    LBRecordSteps(self.controller, [self addGolf]);
}

- (void)testAttachments {
    Vehicle *kept = [self addGolf];
    LBRecordSteps(self.controller, kept);
    LBAttachmentSteps(self.controller, kept);
}

- (void)testPreferences {
    LBPreferenceSteps(self.controller);
}

- (void)testLists {
    LBListSteps(self.controller);
}

/* The Golf's fill-up, the user's currency the euro: what the reports show. */
- (void)testReports {
    LBRecordSteps(self.controller, [self addGolf]);
    LBPreferenceSteps(self.controller);
    LBReportDataSteps(self.controller, @"Family Golf");
    LBReportSteps(self.controller);
}

- (void)testReminders {
    Vehicle *kept = [self addGolf];
    LBRecordSteps(self.controller, kept);
    LBReminderSteps(self.controller, kept);
}

/* Every other kind of record, of the user's lists (a kind of expense, a
   checklist). */
- (void)testKindsOfRecord {
    Vehicle *kept = [self addGolf];
    LBRecordSteps(self.controller, kept);
    LBListSteps(self.controller);
    LBKindSteps(self.controller);
}

/* The month of the Golf's records and reminders, done and cancelled. */
- (void)testCalendar {
    Vehicle *kept = [self addGolf];
    LBRecordSteps(self.controller, kept);
    LBReminderSteps(self.controller, kept);
    LBCalendarSteps(self.controller);
}

- (void)testCalendarView {
    LBCalendarViewAlone();
}

- (void)testQuantityField {
    LBQuantityFieldAlone();
}

- (void)testImport {
    LBImportSteps(self.controller);
}

/* The unit of a reading made elsewhere, as the app's store has it, read
   afresh. */
static NSString *LBAppsUnitOfReading(NSUUID *uuid) {
    NSManagedObjectContext *context = LBAppStore.context;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([MeterReading class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"id == %@", uuid];
    MeterReading *reading = [[context executeFetchRequest:fetch error:NULL] firstObject];
    if (reading) [context refreshObject:reading mergeChanges:NO];
    return reading ? [NSString stringWithFormat:@"%@ %@", reading.mileageQuantity, reading.mileageDistanceUnit.code ?: @"(none)"] : @"(no reading)";
}

/* A reading made elsewhere, in km, of a vehicle metered in miles: synced
   here as it was, and kept so through an import and the sync after it. */
- (void)testReadingElsewhereKeptThroughAnImport {
    NSUUID *reading = LBPoloReadElsewhere(self.controller);
    LBCheck(@"the app has the reading made elsewhere, in km", [LBAppsUnitOfReading(reading) isEqualToString:@"80000 km"], LBAppsUnitOfReading(reading));
    LBImportSteps(self.controller);
    LBCheck(@"after an import and its sync: still in km", [LBAppsUnitOfReading(reading) isEqualToString:@"80000 km"], LBAppsUnitOfReading(reading));
}



/* The same, after the logbook's work as the old self-test did it before
   the import (GNUstep's lost the unit then): the Golf's records, the
   lists, reminders, every kind of record, the calendar (whose steps make
   the Polo and its reading elsewhere). */
- (void)testReadingElsewhereKeptAfterAWholeLogbook {
    Vehicle *kept = [self addGolf];
    LBRecordSteps(self.controller, kept);
    LBListSteps(self.controller);
    LBReminderSteps(self.controller, kept);
    LBKindSteps(self.controller);
    LBCalendarSteps(self.controller);
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([MeterReading class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"vehicle.vehicleName == %@", @"Self-test Polo"];
    NSUUID *reading = [[[LBAppStore.context executeFetchRequest:fetch error:NULL] firstObject] id];
    LBCheck(@"the app has the Polo's reading made elsewhere, in km", reading && [LBAppsUnitOfReading(reading) isEqualToString:@"80000 km"],
            reading ? LBAppsUnitOfReading(reading) : @"no reading");
    if (!reading) return;
    LBImportSteps(self.controller);
    LBCheck(@"after an import and its sync: still in km", [LBAppsUnitOfReading(reading) isEqualToString:@"80000 km"], LBAppsUnitOfReading(reading));
}

- (void)testBicycle {
    LBBicycleSteps(self.controller);
}

- (void)testGenerator {
    LBGeneratorSteps(self.controller);
}

/* The update's review, of the generator's plan. */
- (void)testReview {
    LBGeneratorSteps(self.controller);
    LBReviewSteps(self.controller);
}

- (void)testWorkOrders {
    LBWorkOrderSteps(self.controller, [self addGolf]);
}

- (void)testMaintenance {
    LBMaintenanceSteps(self.controller, [self addGolf]);
}

- (void)testPlacesAndCrews {
    LBPlacesSteps(self.controller, [self addGolf]);
}

- (void)testPlaceWork {
    LBPlaceWorkSteps(self.controller);
}

- (void)testTags {
    Vehicle *golf = [self addGolf];
    LBAddAsset(self.controller.window, @{ @"newAssetName": @"Pool Polo", @"newAssetMake": @"Volkswagen", @"newAssetModel": @"Polo",
                                          @"newAssetYear": @"2019", @"newAssetFuel": @"Petrol" });
    Vehicle *polo = LBVehicleNamed(@"Pool Polo");
    LBCheck(@"the Polo added", polo != nil, nil);
    if (polo) LBTagSteps(self.controller, golf, polo);
}

- (void)testJobs {
    Vehicle *golf = [self addGolf];
    LBAddAsset(self.controller.window, @{ @"newAssetName": @"Pool Polo", @"newAssetMake": @"Volkswagen", @"newAssetModel": @"Polo",
                                          @"newAssetYear": @"2019", @"newAssetFuel": @"Petrol" });
    Vehicle *polo = LBVehicleNamed(@"Pool Polo");
    LBCheck(@"the Polo added", polo != nil, nil);
    if (polo) LBJobSteps(self.controller, golf, polo);
}

- (void)testRequests {
    LBRequestSteps(self.controller, [self addGolf]);
}

- (void)testDetailsAndDueTogether {
    LBGeneratorSteps(self.controller);
    LBDetailSteps(self.controller);
    LBDueTogetherSteps(self.controller);
}

- (void)testMainTrack {
    LBMainTrackSteps(self.controller);
}

- (void)testInvenTree {
    LBInvenTreeSteps(self.controller);
}

- (void)testConnecting {
    LBConnectSteps();
}

/* A run's settings are the run's: the user's saved ones as they were. */
- (void)testSettingsKeptForTheRun {
    NSString *domain = [NSBundle mainBundle].bundleIdentifier;
    NSDictionary *before = domain ? [[NSUserDefaults standardUserDefaults] persistentDomainForName:domain] : nil;
    LBSetDefault(@"LBServer", @"http://example.org/odata/");
    NSDictionary *after = domain ? [[NSUserDefaults standardUserDefaults] persistentDomainForName:domain] : nil;
    LBCheck(@"set for the run: the saved settings as they were, the run's its own",
            (before == after || [before isEqual:after]) && [[[NSUserDefaults standardUserDefaults] stringForKey:@"LBServer"] isEqualToString:@"http://example.org/odata/"],
            after);
}

@end

/* The stock's screens, as a user keeps a workshop's stock: a catalog set
   up, its items, orders, counts, parts used by services. */
@interface LBStockAppTests : LBAppTestCase
@end

@implementation LBStockAppTests

- (void)testStock {
    LBStockSteps(self.controller);
}

/* The stock's screen, with a new catalog. */
- (LBStockWindowController *)stockWithCatalog {
    [NSApp sendAction:@selector(showStock:) to:nil from:nil];
    LBSpin();
    LBStockWindowController *stock = [LBWorkspace current].stock;
    stock.quiet = YES;
    [NSApp sendAction:@selector(newCatalog:) to:[LBWorkspace current] from:nil];
    LBSpin();
    [(LBStockEditor *)LBOpened(stock, [LBCatalogSettingsWindowController class]) close];
    LBShown(stock);
    [stock.tabs selectTabViewItemWithIdentifier:@"items"];
    LBSpin();
    return stock;
}

static NSArray<NSString *> *LBServerSerials(StockItem *item) {
    return [LBServerObjects([StockUnit class], [NSPredicate predicateWithFormat:@"stockItem.id == %@", item.id]) valueForKey:@"serialNumber"];
}

/* An item's units, as a user enters them: Units, +, the serial typed,
   saved, of an item saved already and of a new one before its first save;
   changed by a double click; then found by a scan in Stock's search. */
- (void)testUnits {
    LBStockWindowController *stock = [self stockWithCatalog];
    LBStockItemWindowController *card = LBAddStockItem(stock, @"Router");
    [card.cardTabs selectTabViewItemWithIdentifier:@"units"];
    LBSpin();
    LBClick(card.window, @"addStockUnit");
    LBCheck(@"Units, +: a row for the unit", card.stockUnitsTable.numberOfRows == 1, @(card.stockUnitsTable.numberOfRows));
    LBTypeInRow(card.window, @"the unit's serial", @"SN-0001");
    LBSavedIn(card, @"the unit saved");
    LBCheck(@"the server has the unit, by its serial", [LBServerSerials(card.item) isEqualToArray:@[ @"SN-0001" ]], LBServerSerials(card.item));
    LBCheck(@"none in stock: the unit is not", [LBColumnText(card.stockUnitsTable, @"location", 0) isEqualToString:@"Not in stock"],
            LBColumnText(card.stockUnitsTable, @"location", 0));
    Location *shelf = card.locations.firstObject;
    LBCheck(@"one brought in", [card performAction:@"Adjust" on:card.item parameters:@{ @"At" : shelf, @"Quantity" : [NSDecimalNumber one], @"Reason" : @"Found" }] != nil,
            card.lastError);
    [card.stockUnitsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
    [NSApp sendAction:card.stockUnitsTable.doubleAction to:card.stockUnitsTable.target from:nil];
    LBTypeInRow(card.window, @"the serial, double-clicked", @"SN-0009");
    LBTypeInCell(card.window, @"stockUnitsTable", 2, @"QR-77");
    LBSavedIn(card, @"the serial changed, a tag given");
    LBCheck(@"saved: the unit is the one there", [LBColumnText(card.stockUnitsTable, @"location", 0) isEqualToString:shelf.lbTitle],
            LBColumnText(card.stockUnitsTable, @"location", 0));
    LBCheck(@"the server has the serial changed", [LBServerSerials(card.item) isEqualToArray:@[ @"SN-0009" ]], LBServerSerials(card.item));
    [card close];

    LBClick(LBShown(stock), @"addItem");
    LBStockItemWindowController *fresh = LBOpened(stock, [LBStockItemWindowController class]);
    fresh.quiet = YES;
    LBType(fresh.window, @"itemNameField", @"Switch");
    [fresh.cardTabs selectTabViewItemWithIdentifier:@"units"];
    LBSpin();
    LBClick(fresh.window, @"addStockUnit");
    LBCheck(@"a new item, not saved yet, Units, +: a row for the unit", fresh.stockUnitsTable.numberOfRows == 1, @(fresh.stockUnitsTable.numberOfRows));
    LBTypeInRow(fresh.window, @"the new item's unit's serial", @"SN-0002");
    LBSavedIn(fresh, @"the new item and its unit saved");
    LBCheck(@"the server has the new item's unit", [LBServerSerials(fresh.item) isEqualToArray:@[ @"SN-0002" ]], LBServerSerials(fresh.item));
    [fresh close];

    /* Scanned: typed into the search, then Return, by serial or by tag. */
    for (NSArray *scan in @[ @[ @"sn-0002", @"Switch", @"SN-0002" ], @[ @"QR-77", @"Router", @"SN-0009" ] ]) {
        LBShown(stock);
        [stock.window makeFirstResponder:stock.itemSearch];
        NSTextView *editor = (NSTextView *)stock.itemSearch.currentEditor;
        [editor selectAll:nil];
        [editor insertText:scan[0] replacementRange:NSMakeRange(NSNotFound, 0)];
        [editor doCommandBySelector:@selector(insertNewline:)];
        LBSpin();
        LBStockItemWindowController *shown = LBOpened(stock, [LBStockItemWindowController class]);
        StockUnit *unit = shown.stockUnitList.selectedObjects.firstObject;
        LBCheck([NSString stringWithFormat:@"%@ scanned: %@'s window, at its unit", scan[0], scan[1]],
                [shown.item.itemName isEqualToString:scan[1]] && [shown.cardTabs.selectedTabViewItem.identifier isEqual:@"units"]
                    && [unit.serialNumber isEqualToString:scan[2]],
                [NSString stringWithFormat:@"%@ %@", shown.item.itemName, unit.serialNumber]);
        [shown close];
    }
}

/* The labels to print chosen in the picker shown, which has those ticked
   that have none: that many. */
static void LBPrintPicked(LBStockEditor *editor, NSUInteger ticked) {
    LBPicker *picker = editor.labelPicker;
    LBCheck([NSString stringWithFormat:@"Print Labels…: a picker, those of no label ticked: %lu", (unsigned long)ticked],
            picker && editor.window.attachedSheet == picker.panel && picker.chosenObjects.count == ticked, picker.countText);
    LBClick(picker.panel, @"pickerChoose");
    LBSpin();
    LBCheck(@"printed", !editor.lastError && !editor.labelPicker, editor.lastError);
}

/* The label settings' page chosen in the sidebar, under Settings. */
static LBLabelSettingsController *LBLabelSettings(NSString *page, NSString *title) {
    LBWorkspace *workspace = [LBWorkspace current];
    NSOutlineView *sidebar = workspace.sidebar;
    NSInteger row = -1;
    BOOL under = NO;
    for (NSInteger r = 0; r < sidebar.numberOfRows; r++) {
        id item = [sidebar itemAtRow:r];
        if ([[item valueForKey:@"group"] boolValue]) under = [[item valueForKey:@"title"] isEqual:@"Settings"];
        else if (under && [[item valueForKey:@"title"] isEqual:title]) row = r;
    }
    LBCheck([NSString stringWithFormat:@"the sidebar has %@ under Settings", title], row >= 0, nil);
    LBLabelSettingsController *settings = workspace.settings;
    settings.quiet = YES;
    if (row >= 0) [sidebar selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row] byExtendingSelection:NO];
    LBSpin();
    LBCheck([NSString stringWithFormat:@"%@ chosen there: its page, its lists and tables connected", title], workspace.shownScreen == settings
                && [settings.tabs.selectedTabViewItem.identifier isEqual:page] && settings.printerList && settings.labelList && settings.poolList
                && settings.givenList && settings.printersTable && settings.labelsTable && settings.poolsTable && settings.givenTable,
            settings.tabs.selectedTabViewItem.identifier);
    return settings;
}

/* Locations within others (docs/STOCK.md, Setup): a rack and its shelves
   added at once from Add Shelves…'s sheet, cancelled first; then one of
   them put inside another in the inspector, and taken out. */
- (void)testShelves {
    LBStockWindowController *stock = [self stockWithCatalog];
    [stock showSettings:nil];
    LBSpin();
    LBCatalogSettingsWindowController *settings = LBOpened(stock, [LBCatalogSettingsWindowController class]);
    settings.quiet = YES;
    [settings showTab:@"warehouses"];
    LBSpin();
    [settings.warehouseList setSelectedObjects:@[ settings.warehouses.firstObject ]];
    [settings.locationList setSelectedObjects:@[]];
    LBSpin();
    NSWindow *window = settings.window;
    NSUInteger before = settings.warehouseLocations.count;
    LBClick(window, @"addShelves");
    NSWindow *sheet = settings.shelvesPanel;
    LBCheck(@"Add Shelves…: its sheet, in the warehouse itself", sheet && window.attachedSheet == sheet && settings.shelves && !settings.shelves.within
                && [[(NSPopUpButton *)LBControl(sheet.contentView, @"shelvesIn") titleOfSelectedItem] isEqual:@"The warehouse itself"],
            [(NSPopUpButton *)LBControl(sheet.contentView, @"shelvesIn") itemTitles]);
    LBClick(sheet, @"cancelShelves");
    LBCheck(@"cancelled: none made", !window.attachedSheet && settings.warehouseLocations.count == before && !settings.context.lb_hasUnsavedChanges, settings.context.lb_unsavedChanges);

    LBClick(window, @"addShelves");
    LBType(sheet, @"shelvesRack", @"Main rack");
    LBType(sheet, @"shelvesLastSection", @"B");
    LBType(sheet, @"shelvesFirstShelf", @"3");
    LBType(sheet, @"shelvesLastShelf", @"1");
    LBSpin();
    LBCheck(@"backwards: said, Add off", ![(NSButton *)LBControl(sheet.contentView, @"makeShelves") isEnabled]
                && [[(NSTextField *)LBControl(sheet.contentView, @"shelvesSummary") stringValue] hasPrefix:@"Shelves go"], settings.shelves.summary);
    LBType(sheet, @"shelvesFirstShelf", @"1");
    LBType(sheet, @"shelvesLastShelf", @"2");
    LBSpin();
    LBCheck(@"what it makes, said in the sheet", [[(NSTextField *)LBControl(sheet.contentView, @"shelvesSummary") stringValue]
                isEqual:@"Makes 5 locations: Main rack, and in it A1, A2, B1, B2."], [(NSTextField *)LBControl(sheet.contentView, @"shelvesSummary") stringValue]);
    LBSnapshot(sheet, @"stock-add-shelves");
    LBClick(sheet, @"makeShelves");
    LBCheck(@"added: the sheet gone, five more listed", !window.attachedSheet && settings.warehouseLocations.count == before + 5
                && settings.locationsTable.numberOfRows == (NSInteger)before + 5, [settings.warehouseLocations valueForKey:@"lbTitle"]);
    LBSavedIn(settings, @"the shelves saved");
    Location *rack = nil, *shelf = nil;
    for (Location *each in settings.warehouseLocations) {
        if ([each.locationName isEqual:@"Main rack"]) rack = each;
        if ([each.locationName isEqual:@"B2"]) shelf = each;
    }
    LBCheck(@"B2 in the rack, the server's too", rack && shelf.container == rack && [((Location *)LBServerOf(shelf)).container.id isEqual:rack.id], shelf.lbTitle);

    [settings.locationList setSelectedObjects:@[ shelf ]];
    [settings.locationsTable sendAction:settings.locationsTable.action to:settings.locationsTable.target];
    LBSpin();
    NSInteger row = settings.locationsTable.selectedRow;
    LBCheck(@"the list says what it is inside", [LBColumnText(settings.locationsTable, @"inside", row) isEqual:@"Main rack"], LBColumnText(settings.locationsTable, @"inside", row));
    NSPopUpButton *inside = (NSPopUpButton *)LBControl(window.contentView, @"row-locationsTable-1");
    LBCheck(@"the inspector's Inside: the rack, and not itself to choose", [inside.titleOfSelectedItem isEqual:@"Main rack"]
                && [inside indexOfItemWithTitle:@"Main rack / A1"] >= 0 && [inside indexOfItemWithTitle:@"Main rack / B2"] < 0, inside.itemTitles);
    LBChoose(window, @"row-locationsTable-1", @"Main rack / A1");
    LBCheck(@"put inside A1", [shelf.container.locationName isEqual:@"A1"], shelf.lbTitle);
    LBType(window, @"row-locationsTable-0", @"Blue bin");
    LBSavedIn(settings, @"moved and renamed, saved");
    LBCheck(@"the server's the same", [((Location *)LBServerOf(shelf)).container.locationName isEqual:@"A1"] && [[LBServerOf(shelf) locationName] isEqual:@"Blue bin"], [LBServerOf(shelf) lbTitle]);
    [settings.locationList setSelectedObjects:@[ shelf ]];
    LBSpin();
    LBCheck(@"shown inside it after the save", [inside.titleOfSelectedItem isEqual:@"Main rack / A1"], inside.titleOfSelectedItem);
    LBSnapshot(window, @"stock-shelves");
    LBChoose(window, @"row-locationsTable-1", @"The warehouse itself");
    LBSavedIn(settings, @"taken out, saved");
    LBCheck(@"in the warehouse itself", !shelf.container && ![LBServerOf(shelf) container], shelf.lbTitle);

    [settings.locationList setSelectedObjects:@[ rack ]];
    LBClick(window, @"addShelves");
    LBCheck(@"with the rack chosen: in it at first", settings.shelves.within == rack
                && [[(NSPopUpButton *)LBControl(sheet.contentView, @"shelvesIn") titleOfSelectedItem] isEqual:@"Main rack"],
            [(NSPopUpButton *)LBControl(sheet.contentView, @"shelvesIn") titleOfSelectedItem]);
    LBClick(sheet, @"cancelShelves");
}

/* Labels (docs/STOCK.md, Labels): the codes' prefix and number set, in the
   inspector and in the list; a printer set up on the Settings' Printers
   page, its address one the server allows (Tests/app-check.sh's, which
   prints nothing), tried; a warehouse's locations' labels printed,
   then a unit's, each given a code; those to stick on listed, one said to
   be stuck on; the location then found by its code scanned. */
- (void)testLabels {
    NSString *address = [NSProcessInfo processInfo].environment[@"LB_PRINTERS"];
    LBCheck(@"a print server to print on (LB_PRINTERS)", address.length > 0, nil);
    LBStockWindowController *stock = [self stockWithCatalog];
    [stock showSettings:nil];
    LBSpin();
    LBCatalogSettingsWindowController *settings = LBOpened(stock, [LBCatalogSettingsWindowController class]);
    settings.quiet = YES;
    [settings showTab:@"warehouses"];
    LBSpin();
    [settings.warehouseList setSelectedObjects:@[ settings.warehouses.firstObject ]];
    LBSpin();
    LBClick(settings.window, @"printLocationLabels");
    LBPicker *early = settings.labelPicker;
    if (early) LBClick(early.panel, @"pickerChoose");
    LBCheck(@"no printer yet: said, with where to set one up", [settings.lastError.localizedDescription containsString:@"under Settings"], settings.lastError);

    LBMenuCommand(settings.window, @selector(showLabelCodes:));
    LBSpin();
    LBCheck(@"Go > Label Codes", [LBWorkspace current].shownScreen == [LBWorkspace current].settings, [LBWorkspace current].shownScreen);
    LBLabelSettingsController *labels = LBLabelSettings(@"codes", @"Label Codes");
    LBCheck(@"where each kind's codes come from, and the next of each", labels.poolsTable.numberOfRows == 3
                && [LBColumnText(labels.poolsTable, @"what", 1) isEqual:@"Warehouse locations"] && [LBColumnText(labels.poolsTable, @"nextCode", 1) isEqual:@"LC-00001"],
            [labels.pools valueForKey:@"lbNextCode"]);
    [labels.poolList setSelectedObjects:@[ labels.pools[1] ]];
    LBSpin();
    NSView *inspector = [LBWorkspace current].inspectorPane;
    LBCheck(@"the chosen kind's form in the inspector", [labels.inspectorPages.selectedTabViewItem.identifier isEqual:@"row-poolsTable"]
                && [[(NSTextField *)LBControl(inspector, @"row-poolsTable-1") stringValue] isEqual:@"LC-"], labels.inspectorPages.selectedTabViewItem.identifier);
    LBType(labels.window, @"row-poolsTable-1", @"SHELF-");
    LBType(labels.window, @"row-poolsTable-2", @"");
    LBType(labels.window, @"row-poolsTable-2", @"3");
    LBTypeInCell(labels.window, @"poolsTable", 3, @"7");
    LBSpin();
    LBCheck(@"the form says the next code too", [[(NSTextField *)LBControl(inspector, @"row-poolsTable-4") stringValue] isEqual:@"SHELF-007"],
            [(NSTextField *)LBControl(inspector, @"row-poolsTable-4") stringValue]);
    LBSnapshot(labels.window, @"settings-new-codes");
    LBCheck(@"its prefix, digits and number typed: the next code says so", [LBColumnText(labels.poolsTable, @"nextCode", 1) isEqual:@"SHELF-007"],
            LBColumnText(labels.poolsTable, @"nextCode", 1));
    LBSavedIn(labels, @"the codes' settings saved");

    LBLabelSettings(@"printers", @"Printers");
    LBClick(labels.window, @"addPrinter");
    LBTypeInRow(labels.window, @"the printer's name", @"Zebra");
    LBTypeInCell(labels.window, @"printersTable", 1, @"ipp://127.0.0.1:1/printers/Other");
    LBSavedIn(labels, @"the printer saved");
    LBCheck(@"a new printer's labels: 58 by 40 mm", LBIs(labels.printers.firstObject.labelWidth, @"58") && LBIs(labels.printers.firstObject.labelHeight, @"40"),
            labels.printers.firstObject.lbTitle);
    LBClick(labels.window, @"printTestLabel");
    LBSpin();
    LBCheck(@"an address the server does not allow: refused, in its words", [labels.lastError.localizedDescription containsString:@"LB_PRINTERS"],
            labels.lastError);
    LBType(labels.window, @"row-printersTable-1", address);
    LBClick(labels.window, @"printTestLabel");
    LBSpin();
    LBCheck(@"its address put right: the test label printed", !labels.lastError, labels.lastError);

    [settings showTab:@"warehouses"];
    LBSpin();
    LBClick(settings.window, @"addLocation");
    LBTypeInRow(settings.window, @"a location's name", @"Shelf A");
    LBClick(settings.window, @"printLocationLabels");
    LBPrintPicked(settings, settings.warehouseLocations.count);
    Location *shelf = nil;
    for (Location *each in settings.locationList.arrangedObjects) if ([each.locationName isEqualToString:@"Shelf A"]) shelf = each;
    LBCheck(@"the shelf has a code, shown, its label to stick on", [shelf.assetTag hasPrefix:@"SHELF-0"] && [shelf.lbLabelState isEqualToString:@"To stick on"],
            [NSString stringWithFormat:@"%@ %@", shelf.assetTag, shelf.lbLabelState]);
    LBSnapshot(settings.window, @"stock-locations");
    Location *kept = LBServerOf(shelf);
    LBCheck(@"the server's the same", [kept.assetTag isEqualToString:shelf.assetTag] && kept.label, kept.assetTag);

    LBStockItemWindowController *card = LBAddStockItem(stock, @"Router");
    [card.cardTabs selectTabViewItemWithIdentifier:@"units"];
    LBSpin();
    LBClick(card.window, @"addStockUnit");
    LBTypeInRow(card.window, @"the unit's serial", @"SN-0001");
    LBClick(card.window, @"printUnitLabels");
    LBPrintPicked(card, 1);
    StockUnit *unit = card.stockUnitList.arrangedObjects[0];
    LBCheck(@"the unit has a code, its label to stick on", [unit.assetTag hasPrefix:@"LB-"]
                && [LBColumnText(card.stockUnitsTable, @"label", 0) isEqualToString:@"To stick on"], unit.assetTag);
    LBSnapshot(card.window, @"stock-units");
    [card close];

    LBLabelSettings(@"codes", @"Label Codes");
    LBCheck(@"the codes given, the unit's the last", labels.givenTable.numberOfRows == (NSInteger)settings.warehouseLocations.count + 1
                && [LBColumnText(labels.givenTable, @"code", 0) isEqual:unit.assetTag] && [LBColumnText(labels.givenTable, @"thing", 0) isEqual:@"Router"],
            [labels.codesGiven valueForKey:@"assetTag"]);
    LBSnapshot(labels.window, @"settings-codes");
    LBLabelSettings(@"printers", @"Printers");
    NSUInteger all = labels.labelsToStickOn.count;
    LBCheck(@"the labels to stick on: the locations' and the unit's", all == settings.warehouseLocations.count + 1 && labels.labelsTable.numberOfRows == (NSInteger)all,
            [labels.labelsToStickOn valueForKey:@"lbTitle"]);
    for (Label *each in labels.labelList.arrangedObjects) if ([each.location.id isEqual:shelf.id]) [labels.labelList setSelectedObjects:@[ each ]];
    LBSnapshot(labels.window, @"settings-printers");
    LBClick(labels.window, @"markStuckOn");
    LBSpin();
    [settings showTab:@"warehouses"];
    LBSpin();
    LBCheck(@"the shelf's stuck on: no longer listed", !labels.lastError && labels.labelsToStickOn.count == all - 1
                && [shelf.lbLabelState isEqualToString:@"Stuck on"], labels.lastError ?: shelf.lbLabelState);
    [settings.warehouseList setSelectedObjects:@[]];

    LBShown(stock);
    [stock.window makeFirstResponder:stock.itemSearch];
    NSTextView *editor = (NSTextView *)stock.itemSearch.currentEditor;
    [editor selectAll:nil];
    [editor insertText:shelf.assetTag replacementRange:NSMakeRange(NSNotFound, 0)];
    [editor doCommandBySelector:@selector(insertNewline:)];
    LBSpin();
    LBCheck(@"the shelf's code scanned: the warehouses' page, at the shelf", [settings.tabs.selectedTabViewItem.identifier isEqual:@"warehouses"]
                && [LBWorkspace current].shownScreen == settings && settings.locationList.selectedObjects.firstObject == shelf,
            settings.locationList.selectedObjects);

    /* The shelf's label, typed on a new one: asked as it is saved. */
    LBMainWindowController *main = [LBWorkspace current].windowController;
    NSString *code = [shelf.assetTag copy];
    LBClick(settings.window, @"addLocation");
    LBTypeInRow(settings.window, @"a second location's name", @"Shelf B");
    Location *other = settings.locationList.selectedObjects.firstObject;
    LBTypeInCell(settings.window, @"locationsTable", 3, code);
    LBSavedIn(settings, @"the new shelf saved");
    LBCheck(@"Shelf A's code typed on Shelf B: asked, not moved: B with none, A as it was", [main.lastAsked containsString:code] && other != shelf
                && [other.locationName isEqual:@"Shelf B"] && !other.assetTag && [shelf.assetTag isEqual:code], main.lastAsked);
    main.movesLabels = YES;
    LBTypeInCell(settings.window, @"locationsTable", 3, code);
    LBMenuCommand(settings.window, @selector(save:));
    LBSpin();
    LBCheck(@"nothing left to save", !settings.context.lb_hasUnsavedChanges && !settings.lastError, settings.lastError ?: settings.context.lb_unsavedChanges);
    LBCheck(@"moved: B's, A with none, the server's the same", [other.assetTag isEqual:code] && !shelf.assetTag && !shelf.label
                && [[LBServerOf(other) assetTag] isEqual:code] && ![LBServerOf(shelf) assetTag], settings.lastError ?: other.assetTag);
    main.movesLabels = NO;
}

@end

/* The README's pictures (Tests/pictures.sh, over a server
   Tests/sample-logbook.py filled: LB_SERVICE_ROOT; LB_SNAPSHOTS where they
   go). Not a suite of make check's: run by name. */
@interface LBPictureTests : LBAppTestCase
@end

@implementation LBPictureTests

+ (NSString *)user {
    return @"alex@example.org";
}

- (void)testPictures {
    LBPictureSteps(self.controller);
}

@end

/* How long what a user does takes (LB_TIMING=1): MainTrack's bicycles
   imported, then each part of the window timed. Not a suite of make
   check's: run by name. */
@interface LBTimingTests : LBAppTestCase
@end

@implementation LBTimingTests

- (void)testTiming {
    LBTimingSteps(self.controller);
}

@end
