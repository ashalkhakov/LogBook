#import "LBReportsController.h"
#import "LBMainWindowController.h"
#import "LBReportData.h"
#import "LBDisplay.h"

/* The order the picker offers them in: the most asked for first. */
static NSString * const LBReportNames[] = { @"CostsByMonth", @"Fuel", @"Logbook", @"Maintenance" };

@implementation LBReportsController {
    NSArray<NSURL *> *_reports;
    /* What the Reports tab shows is behind (the report chosen, the vehicle
       chosen): worked out again only as the tab is shown, as working it out
       lays the whole report out again (2.7 s a vehicle on Linux). */
    BOOL _reportStale, _vehicleStale;
}

/* Whether the Reports tab is shown: its view in the window. */
- (BOOL)isShown {
    return _reportArea.window != nil;
}

- (void)tabShown {
    if (_reportStale) [self chooseReport:nil];
    else if (_vehicleStale) [self vehicleChosen];
}

- (void)awakeFromNib {
    [super awakeFromNib];
    NSMutableArray *reports = [NSMutableArray array];
    for (NSUInteger i = 0; i < sizeof LBReportNames / sizeof *LBReportNames; i++) {
        NSURL *url = [[NSBundle bundleForClass:[LBReportsController class]] URLForResource:LBReportNames[i] withExtension:@"rdl"];
        if (url) [reports addObject:url];
    }
    _reports = reports;
    _viewer = [[RDLReportViewController alloc] init];
    _viewer.dataSource = self;
    NSView *view = _viewer.view;
    view.frame = _reportArea.bounds;
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [_reportArea addSubview:view];
    [_reportPicker removeAllItems];
    for (NSUInteger i = 0; i < reports.count; i++) {
        NSString *xml = [NSString stringWithContentsOfURL:reports[i] encoding:NSUTF8StringEncoding error:NULL];
        RDLReport *report = xml ? [RDLParser reportFromXMLString:xml error:NULL] : nil;
        [_reportPicker addItemWithTitle:report.name.length ? report.name : [reports[i] URLByDeletingPathExtension].lastPathComponent];
        _reportPicker.lastItem.tag = (NSInteger)i;
    }
}

- (IBAction)chooseReport:(id)sender {
    _reportStale = ![self isShown];
    if (_reportStale) return;
    NSInteger index = _reportPicker.selectedTag;
    if (index < 0 || index >= (NSInteger)_reports.count) return;
    NSError *error = nil;
    if (![_viewer loadURL:_reports[(NSUInteger)index] error:&error]) {
        NSLog(@"Logbook: report %@ not read: %@", _reports[(NSUInteger)index].lastPathComponent, error.localizedDescription);
        return;
    }
    [self vehicleChosen];
}

- (void)vehicleChosen {
    _vehicleStale = ![self isShown];
    if (_vehicleStale || !_viewer.report) return;
    Vehicle *vehicle = _windowController.vehicles.selectedObjects.firstObject;
    [_viewer setValue:vehicle.lbTitle ?: @"" forParameter:@"Vehicle"];
}

- (id)rowsForDataSet:(NSString *)dataSetName inReport:(RDLReport *)report parameters:(NSDictionary<NSString *, id> *)parameters {
    LBReportData *data = [[LBReportData alloc] initWithContext:_windowController.context];
    Vehicle *vehicle = _windowController.vehicles.selectedObjects.firstObject;
    NSError *error = nil;
    NSArray *rows = @[];
    if ([dataSetName isEqualToString:@"Costs"]) {
        rows = [data costsByMonth:&error];
    } else if ([dataSetName isEqualToString:@"FillUps"]) {
        rows = vehicle ? [data fillUpsOfVehicle:vehicle error:&error] : @[];
    } else if ([dataSetName isEqualToString:@"Records"]) {
        id from = parameters[@"From"], to = parameters[@"To"];
        rows = vehicle ? [data recordsOfVehicle:vehicle from:[from isKindOfClass:[NSDate class]] ? from : nil
                                             to:[to isKindOfClass:[NSDate class]] ? to : nil]
                       : @[];
    } else if ([dataSetName isEqualToString:@"Assets"] || [dataSetName isEqualToString:@"Classes"]
               || [dataSetName isEqualToString:@"Failures"]) {
        id from = parameters[@"From"], to = parameters[@"To"];
        NSDate *start = [from isKindOfClass:[NSDate class]] ? from : nil, *end = [to isKindOfClass:[NSDate class]] ? to : nil;
        rows = [dataSetName isEqualToString:@"Assets"]    ? [data indicatorsOfAssetsFrom:start to:end]
               : [dataSetName isEqualToString:@"Classes"] ? [data indicatorsOfClassesFrom:start to:end]
                                                          : [data failuresFrom:start to:end];
    } else {
        return nil;
    }
    if (!rows) NSLog(@"Logbook: %@ not worked out: %@", dataSetName, error.localizedDescription);
    return rows ?: @[];
}

@end
