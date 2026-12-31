// Labels and their printers (docs/STOCK.md, Labels). A location's or a
// unit's label carries its code (LBTags.h) and what it is; it is printed by
// the server on one of the catalog's printers (Server/LBPrintActions.h),
// then stuck on, which a scan of it where it is says. A thing has one
// label, as last printed: printed again, it is to be stuck on again.
// Core Data only: the server, the desktop and the phone share it.

#pragma once
#import <CoreData/CoreData.h>
#import "LBTags.h"
#import "Label+CoreDataClass.h"
#import "Printer+CoreDataClass.h"
#import "Catalog+CoreDataClass.h"
#import "Warehouse+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// What a label is of: a location, a unit.
@protocol LBLabelled <NSObject>
@property (nullable, nonatomic, copy) NSString *assetTag;
@property (nullable, nonatomic, copy) NSUUID *id;
@property (nullable, nonatomic, strong) Label *label;
@property (nullable, nonatomic, readonly) Catalog *lb_labelCatalog;
// What its label says beside the code: its name, and the rest under it (a
// location's warehouse and what it is within; a unit's serial number).
@property (nonatomic, readonly, copy) NSString *lb_labelTitle;
@property (nonatomic, readonly, copy) NSString *lb_labelDetail;
// "", "To stick on" or "Stuck on", as a list says it.
@property (nonatomic, readonly, copy) NSString *lbLabelState;
// Its label printed on the printer then: its code made where it has none,
// and to be stuck on.
- (Label *)lb_labelPrintedOn:(nullable Printer *)printer at:(NSDate *)moment;
@end

@interface Location (LBLabels) <LBLabelled>
@end
@interface StockUnit (LBLabels) <LBLabelled>
@end

@interface Label (LBLabels)
// What it is of; nil, removed.
@property (nullable, nonatomic, readonly) NSManagedObject<LBLabelled> *lb_thing;
@property (nonatomic, readonly) BOOL lb_isToStickOn;
// What it says, as a list does.
@property (nonatomic, readonly, copy) NSString *lbTitle;
@property (nonatomic, readonly, copy) NSString *lbDetail;
@property (nonatomic, readonly, copy) NSString *lbCode;
// Stuck on then, its code read where it is.
- (void)lb_stuckOnAt:(NSDate *)moment;
@end

@interface Printer (LBLabels)
// "ZP888 (76.2 × 89.96 mm)", as a list to choose from says it.
@property (nonatomic, readonly, copy) NSString *lbTitle;
@end

@interface Catalog (LBLabels)
// Its printers, by name; a new one, of the size and resolution most label
// printers have (a 3 × 3.5 inch label, 203 dots an inch), to be named.
@property (nonatomic, readonly) NSArray<Printer *> *lb_printers;
- (Printer *)lb_newPrinterNamed:(NSString *)name;
// The labels printed and not stuck on yet, the last printed first.
@property (nonatomic, readonly) NSArray<Label *> *lb_labelsToStickOn;
@end

@interface NSManagedObjectContext (LBLabels)
// Before a save: the label of a location or a unit removed goes with it.
- (void)lb_removeLabelsOfNothing;
@end

NS_ASSUME_NONNULL_END
