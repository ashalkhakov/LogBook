// Labels and their printers (docs/STOCK.md, Labels). The label of a
// location, a unit (so of an asset) or a place carries its code (LBTags.h)
// and what it is; it is printed by the server on one of the printers, which
// stock and maintenance share (Server/LBPrintActions.h), then stuck on, which a scan of it where it is says. A thing has one
// label, as last printed: printed again, it is to be stuck on again.
// Core Data only: the server, the desktop and the phone share it.

#pragma once
#import <CoreData/CoreData.h>
#import "LBTags.h"
#import "Label+CoreDataClass.h"
#import "Printer+CoreDataClass.h"
#import "TagAssignment+CoreDataClass.h"
#import "Catalog+CoreDataClass.h"
#import "Warehouse+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

// What a label is of: a location, a unit, a place.
@protocol LBLabelled <NSObject>
@property (nullable, nonatomic, copy) NSString *assetTag;
@property (nullable, nonatomic, copy) NSUUID *id;
@property (nullable, nonatomic, strong) Label *label;
// What its label says beside the code: its name, and the rest under it (a
// location's warehouse and what it is within; a unit's serial number; what
// a place is within).
@property (nonatomic, readonly, copy) NSString *lb_labelTitle;
@property (nonatomic, readonly, copy) NSString *lb_labelDetail;
// "", "To stick on" or "Stuck on", as a list says it.
@property (nonatomic, readonly, copy) NSString *lbLabelState;
// Its label printed on the printer then: its code made where it has none,
// and to be stuck on.
- (Label *)lb_labelPrintedOn:(nullable Printer *)printer at:(NSDate *)moment;
@end

// The code, read off a label already there, given to the thing: taken from
// what had it, which is left with no code and no label. NO, and why: the
// code is empty. Nothing saved.
FOUNDATION_EXPORT BOOL LBGiveCode(NSManagedObject<LBLabelled> *thing, NSString *code, NSError **error);

@interface Location (LBLabels) <LBLabelled>
@end
@interface StockUnit (LBLabels) <LBLabelled>
@end
@interface FunctionalLocation (LBLabels) <LBLabelled>
@end

// A code given to a thing while it is on another: it is moved only where
// the user, asked, says so, and by the server (LBPrinting.h).
@interface LBCodeMove : NSObject
@property (nonatomic, readonly, strong) NSManagedObject<LBLabelled> *thing;
@property (nonatomic, readonly, strong) NSManagedObject<LBLabelled> *from;
@property (nonatomic, readonly, copy) NSString *code;
// The question, and what moving it does.
@property (nonatomic, readonly, copy) NSString *question;
@property (nonatomic, readonly, copy) NSString *consequence;
@end

@interface NSManagedObjectContext (LBCodeMoves)
// The codes given here, not saved yet, that are on something else: each
// taken back, its thing with the code it had, for the rest to be saved.
- (NSArray<LBCodeMove *> *)lb_takeBackCodesInUse;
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
// Every label here printed and not stuck on yet, the last printed first.
+ (NSArray<Label *> *)lb_toStickOnInContext:(NSManagedObjectContext *)context;
@end

@interface TagAssignment (LBLabels)
// What the code was given to, and by whom, as a list says it ("": removed
// since, not known).
@property (nonatomic, readonly, copy) NSString *lbTitle;
@property (nonatomic, readonly, copy) NSString *lbGivenBy;
// Every one here, the last given first.
+ (NSArray<TagAssignment *> *)lb_allInContext:(NSManagedObjectContext *)context;
@end

@interface Printer (LBLabels)
// "ZP888 (58 × 40 mm)", as a list to choose from says it.
@property (nonatomic, readonly, copy) NSString *lbTitle;
// Every printer, by name.
+ (NSArray<Printer *> *)lb_allInContext:(NSManagedObjectContext *)context;
// A new one, of the labels and resolution most have here (58 × 40 mm, 203
// dots an inch), its address to be given.
+ (Printer *)lb_newNamed:(NSString *)name inContext:(NSManagedObjectContext *)context;
@end

@interface Catalog (LBLabels)
// The labels of its locations and units printed and not stuck on yet, the
// last printed first.
@property (nonatomic, readonly) NSArray<Label *> *lb_labelsToStickOn;
@end

@interface NSManagedObjectContext (LBLabels)
// Before a save: the label of a thing removed goes with it.
- (void)lb_removeLabelsOfNothing;
@end

NS_ASSUME_NONNULL_END
