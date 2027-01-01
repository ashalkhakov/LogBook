// What the app does with schedules and reminders (docs/PROCESSES.md): the
// procedures, not derivations. Each changes objects of the model in their
// context, and nothing else: no save, no request. The model's rules,
// checked at save by the generated code, say whether what a procedure
// leaves may be kept. Foundation and Core Data only: the server runs them
// (its actions, and its save of an event), and so will the mobile app,
// offline.
//
// Deterministic: what a procedure makes is named by what it is made of. Its
// id is a name-based UUID (version 5: SHA-1 of Logbook's namespace and the
// name), the name saying the source object's id and the purpose:
//
//   a schedule's first reminder   "start of <schedule id>" ("... after <n>"
//                                 when it had n reminders before)
//   a reminder's next             "next of <reminder id>"
//   a cancelled one's replacement "replacement of <reminder id>"
//   a reminder's nth rescheduling "<reminder id> rescheduled <n>"
//
// (ids written as lower-case UUIDs), so two devices that carry out the
// same procedure on the same objects, offline, make the same objects, and
// their syncs meet as one. What is chosen among several (the latest event
// of the work, the earliest of the reminders an event may close) is chosen
// by moment, then by id: never by the order objects were fetched in.
//
// Dates of the model (Date: due on, cancelled on) are days as its queries
// have them: Gregorian, in UTC (LBDay). Moments are moments.

#pragma once
#import <CoreData/CoreData.h>
#import "Record+CoreDataClass.h"
#import "Event+CoreDataClass.h"
#import "Schedule+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "Rescheduling+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "VolumeUnit+CoreDataClass.h"
#import "ExpenseKind+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"
#import "Checklist+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import "Option+CoreDataClass.h"
#import "ExchangeRate+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "Asset+CoreDataClass.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const LBProceduresErrorDomain;
typedef NS_ENUM(NSInteger, LBProceduresErrorCode) {
    // What was asked cannot be done (a done reminder cancelled, nothing to
    // move a reminder to): the message says why. Nothing was changed.
    LBProceduresErrorRefused = 1,
    // Discarding a record would delete the next reminder its closing made,
    // which has been touched since (moved, closed, noted): the owner says
    // whether to keep it (LBNextRemindersErrorKey: those reminders). Nothing
    // was changed.
    LBProceduresErrorNextReminderTouched = 2,
};
// The touched next reminders of an LBProceduresErrorNextReminderTouched.
FOUNDATION_EXPORT NSString * const LBNextRemindersErrorKey;

// The name-based UUID of a name, in Logbook's namespace
// (3dfab34a-71f4-530a-98a1-5e6711f543a6, itself uuid5(URL,
// "https://github.com/ashalkhakov/LogBook/reminders")): Python's
// uuid.uuid5(namespace, name).
FOUNDATION_EXPORT NSUUID *LBNamedUUID(NSString *name);
// Now, to the second: what a record made now is at. A moment the server
// sends back as JSON keeps milliseconds; one of whole seconds compares the
// same on both sides.
FOUNDATION_EXPORT NSDate *LBNow(void);
// The currency of this device's locale (else euros).
FOUNDATION_EXPORT NSString *LBDeviceCurrency(void);
// A procedure's refusal, saying why (LBProceduresErrorRefused); and that
// refusal put in the error, NO returned.
FOUNDATION_EXPORT NSError *LBRefusal(NSString *why);
FOUNDATION_EXPORT BOOL LBFail(NSError *_Nullable *_Nullable error, NSString *why);
// A quantity as given: a number, or a decimal string with a point; nil
// for anything else.
FOUNDATION_EXPORT NSDecimalNumber *_Nullable LBQuantityOf(id _Nullable value);

// One more than the highest of the objects' key (a running number, a
// position): 1 for none.
FOUNDATION_EXPORT int32_t LBNextOf(id<NSFastEnumeration> _Nullable objects, NSString *key);
// The earlier, and the later, of two moments, either of which may be none.
FOUNDATION_EXPORT NSDate *_Nullable LBEarlier(NSDate *_Nullable a, NSDate *_Nullable b);
FOUNDATION_EXPORT NSDate *_Nullable LBLater(NSDate *_Nullable a, NSDate *_Nullable b);
// The day here of a moment, as a model day: what a day picker means.
FOUNDATION_EXPORT NSDate *LBLocalDay(NSDate *moment);
// The day of a moment, as the model's date() has it: its start, in UTC.
// A day (a model day, midnight UTC) is its own.
FOUNDATION_EXPORT NSDate *LBDay(NSDate *moment);
// The day of a moment where the zone named is, as dateIn() has it: that
// day as a model day; UTC's for no zone, or a name no zone has.
FOUNDATION_EXPORT NSDate *LBDayIn(NSDate *moment, NSString *_Nullable zone);
// An event's day: where it happened, else where its vehicle's owner lives
// (docs/PROCESSES.md: Days and time zones).
FOUNDATION_EXPORT NSDate *LBEventDay(Event *event);
// A moment's day where the vehicle's owner lives: today there; the day a
// reminder was set.
FOUNDATION_EXPORT NSDate *LBOwnerDay(Asset *_Nullable vehicle, NSDate *moment);
// A day so many months on, as addMonths() has it.
FOUNDATION_EXPORT NSDate *LBAddMonths(NSDate *day, NSInteger months);

@class MaintenanceType;

// A work order's states (the model's WorkState) and its types of
// maintenance (MaintenanceType, EN 13306; reference data): a service
// entered after the fact is done, preventive and predetermined unless it
// says otherwise; a repair is corrective.
FOUNDATION_EXPORT NSString * const LBWorkDraft;
FOUNDATION_EXPORT NSString * const LBWorkPlanned;
FOUNDATION_EXPORT NSString * const LBWorkDone;
FOUNDATION_EXPORT NSString * const LBWorkClosed;
FOUNDATION_EXPORT NSString * const LBWorkCancelled;
FOUNDATION_EXPORT NSString * const LBPreventivePredetermined;
FOUNDATION_EXPORT NSString * const LBPreventiveConditionBased;
FOUNDATION_EXPORT NSString * const LBCorrectiveDeferred;
FOUNDATION_EXPORT NSString * const LBCorrectiveImmediate;

// The class's object of the id (a UUID, or its string) in the context:
// one inserted and not yet saved, else one saved; nil for none. Of the
// code (a unit's, of the model's reference data); nil for none, or no
// code.
@interface NSManagedObject (LBFinding)
+ (nullable instancetype)lb_withID:(nullable id)identifier inContext:(nullable NSManagedObjectContext *)context;
+ (nullable instancetype)lb_withCode:(nullable id)code inContext:(nullable NSManagedObjectContext *)context;
// The class's objects the predicate takes (nil: all) in the context, those
// deleted there left out, sorted so (nil: as fetched). The rows fetched
// read into the objects already there, what was changed there kept. nil,
// and why, where the fetch fails.
+ (nullable NSArray *)lb_where:(nullable NSPredicate *)predicate sortedBy:(nullable NSArray<NSSortDescriptor *> *)order
                     inContext:(nullable NSManagedObjectContext *)context error:(NSError **)error;
@end

@interface User (LBProcedures)
// The user of the email (its case aside) in the context, else one made of
// it: a user is named by their email, and need not have signed in yet.
+ (User *)lb_withEmail:(NSString *)email inContext:(NSManagedObjectContext *)context;
// Their units: theirs, else kilometres and litres.
@property (nonatomic, readonly, nullable) DistanceUnit *lb_distanceUnit;
@property (nonatomic, readonly, nullable) VolumeUnit *lb_volumeUnit;
// What their costs are in: the currency they prefer, else this device's
// locale's.
@property (nonatomic, readonly) NSString *lbCurrency;
@end

@interface MaintenanceType (LBProcedures)
// The type of the name, in the context; nil where it has none.
+ (nullable MaintenanceType *)lb_named:(NSString *)name inContext:(NSManagedObjectContext *)context;
// The types (EN 13306), by name; the one a new work order is of unless it
// says otherwise: corrective, deferred.
+ (NSArray<MaintenanceType *> *)lb_allInContext:(nullable NSManagedObjectContext *)context;
+ (nullable MaintenanceType *)lb_defaultInContext:(nullable NSManagedObjectContext *)context;
@end

@interface Event (LBProcedures)
// Whether the event does the reminder's work (its schedule's, or its own):
// a service with an item of the task, an expense of the kind, an inspection
// through the checklist.
- (BOOL)lb_doesWorkOfReminder:(Reminder *)reminder;
// Whether it may close the reminder: it does its work, it is of its
// vehicle, on or after the day the reminder was set, and the reminder is
// not cancelled.
- (BOOL)lb_mayCloseReminder:(Reminder *)reminder;
// Of two events, whether this one came first: by moment, then by id.
- (BOOL)lb_isBeforeEvent:(Event *)other;
@end

@interface Schedule (LBProcedures)
// Its reminder open (neither done nor cancelled); nil when none.
@property (nonatomic, readonly, nullable) Reminder *lb_openReminder;
// The latest event of its vehicle that did its work; nil when none.
@property (nonatomic, readonly, nullable) Event *lb_lastDoneBy;

// Its first reminder (PROCESSES.md 2), entered by the user and set at now:
// due its intervals after where it is counted from, which is the moment and
// distance given; else the latest event of the vehicle that did its work,
// its moment and its distance (the vehicle's latest at its moment where it
// has none); else now and the vehicle's latest distance (what it was
// acquired at, where no event says one). A distance where
// none is known is left out (due on a date only); refused when it would be
// due at nothing, or the schedule has an open reminder already.
- (nullable Reminder *)lb_startFrom:(nullable NSDate *)lastDone
                            mileage:(nullable NSDecimalNumber *)mileage
                               unit:(nullable DistanceUnit *)unit
                                 by:(User *)user
                                 at:(NSDate *)now
                              error:(NSError **)error;

// The schedule changed (PROCESSES.md 11): not in place, but a new one going
// on from it ("continuation of" its id), of its vehicle, entered by the
// user, for the work (one of the three) and intervals given, with the
// note. Its open reminder goes with it, due anew by the new intervals from
// where it is counted from; one touched (moved, noted, ...) is cancelled
// today instead, and the new schedule started from where it was counted
// from; with none open, the new one is started (as -lb_startFrom: with
// nothing given). *cancelled is the reminder cancelled so, else nil.
// Refused for a schedule changed already (change the one it goes on in),
// for no work or more than one, and for no interval; and for one that
// follows a plan task (the maker's plan: changed in Stock).
- (nullable Schedule *)lb_continueWithTask:(nullable NSString *)task
                               expenseKind:(nullable ExpenseKind *)expenseKind
                                 checklist:(nullable Checklist *)checklist
                                  interval:(nullable NSDecimalNumber *)interval
                                      unit:(nullable DistanceUnit *)unit
                                    months:(int32_t)months
                                      note:(nullable NSString *)note
                                        by:(User *)user
                                        at:(NSDate *)now
                                 cancelled:(Reminder *_Nullable *_Nullable)cancelled
                                     error:(NSError **)error;
@end

@interface Schedule (LBPlans)
// Taken off its product's plan, as the migration's review does (docs/CSDP.md,
// A unit that is an asset): the asset's own from now, as it is, its
// reminders kept. Its plan task, followed by no other schedule then, is
// deleted (no asset made later follows it); the work's other plan task of
// the product, then the only one, loses the note that said they conflicted.
// Nothing for a schedule that follows no plan task.
- (void)lb_takeOffPlan;
@end

@interface Reminder (LBProcedures)
// Neither done nor cancelled.
@property (nonatomic, readonly) BOOL lb_isOpen;
// Its work: its schedule's, or its own (one of the three).
@property (nonatomic, readonly, nullable) NSString *lb_task;
@property (nonatomic, readonly, nullable) ExpenseKind *lb_expenseKind;
@property (nonatomic, readonly, nullable) Checklist *lb_checklist;
// The reminder its closing made (PROCESSES.md 5): its schedule's reminder
// of the id "next of" it; nil when there is none.
@property (nonatomic, readonly, nullable) Reminder *lb_nextReminder;
// Changed by the user since it was made: moved, noted, with an attachment,
// cancelled, replacing or replaced. Settling (below) does not change such a
// reminder made next unless told to.
@property (nonatomic, readonly) BOOL lb_isTouched;

// Closed by the event (PROCESSES.md 4): a reminder is done only by an
// event, one that may close it (-lb_mayCloseReminder:). What closes it is
// what settling its vehicle says (below): the earliest event that may, so
// this one, unless an earlier one closes it. For a schedule's reminder the
// next is made (5): set at the moment done, due on the day done plus the
// schedule's months, as ReminderNextDue says, and at the event's distance
// plus its interval, in the event's unit; none is made for a schedule that
// recurs after a distance, closed by an event at none. Refused for one done
// or cancelled already.
- (BOOL)lb_completeByEvent:(nullable Event *)event next:(Reminder *_Nullable *_Nullable)next error:(NSError **)error;

// Moved (PROCESSES.md 6) to the day or the distance given (nil: as it is),
// what it was due at before, and what it is due at after, recorded with the
// move, made at now by the user. Refused for one that is not open, or a move to where it is due
// already.
- (nullable Rescheduling *)lb_rescheduleToDate:(nullable NSDate *)date
                                       mileage:(nullable NSDecimalNumber *)mileage
                                          unit:(nullable DistanceUnit *)unit
                                          note:(nullable NSString *)note
                                            by:(User *)user
                                            at:(NSDate *)now
                                         error:(NSError **)error;

// Cancelled (PROCESSES.md 8) on the day given (now's, for none); with a
// due day or distance, a replacement made that replaces it: of its
// vehicle, for its work (from its schedule, where it has one), entered by
// the user, set at now. Refused for one that is not open.
- (BOOL)lb_cancelOn:(nullable NSDate *)day
      replacementDueDate:(nullable NSDate *)dueDate
                 mileage:(nullable NSDecimalNumber *)mileage
                    unit:(nullable DistanceUnit *)unit
                      by:(User *)user
                      at:(NSDate *)now
             replacement:(Reminder *_Nullable *_Nullable)replacement
                   error:(NSError **)error;
@end

@interface StockUnit (LBProcedures)
// How far it has worn, in the unit, as a component: each time it was
// fitted, what its vehicle covered from that change's reading until it was
// removed (or fitted elsewhere, or the unit it was fitted into removed),
// or else until the vehicle's latest reading; less the virtual trips then
// where the change skips them. nil: never fitted, or at no reading.
- (nullable NSDecimalNumber *)lb_wornIn:(DistanceUnit *)unit;
// The asset it is fitted to now (directly, or in a unit fitted to it);
// nil: not fitted (in stock, or gone).
- (nullable Asset *)lb_fittedTo;
// The asset it was fitted to at the moment (fitted then, and that fit not
// over yet: removed, fitted elsewhere, or the unit it was fitted into
// removed after it); nil: not fitted then.
- (nullable Asset *)lb_fittedToAt:(NSDate *)moment;
@end

@class Attachment;
@interface Record (LBProcedures)
// Discarded, as entered in error (PROCESSES.md 9). For an event, its
// vehicle is settled without it first: what it closed is closed by the
// next event that may, or reopened, the next reminders that made changed
// or deleted with it. Where one of those was touched, keep says what the
// owner chose: nil, refused (LBProceduresErrorNextReminderTouched) before
// anything is changed; NO, it is changed or deleted all the same. YES,
// keeping it, is refused (LBProceduresErrorRefused): a reminder is done
// only by an event, and keeping the next would leave the one the record
// closed done by nothing. Then the record is deleted.
- (BOOL)lb_discardKeepingNextReminders:(nullable NSNumber *)keep error:(NSError **)error;
// What it concerns (docs/CSDP.md, step 3, 11, Record concerns Asset): its
// asset, then the asset that one was fitted in at the record's moment (an
// event's, a document's or a tyre set's date; now, for one with none, a
// work order not planned yet), then what that was fitted in then, up to
// the equipment unit. Worked out from the component changes, never
// stored: ORMKit derives no recursion. Empty: of no asset.
@property (nonatomic, readonly) NSArray<Asset *> *lb_concerns;
// A file attached to it, the content its, which syncs with it: named so,
// or, a photo taken, by its id (.jpg). Nothing saved.
- (Attachment *)lb_attach:(NSData *)content named:(nullable NSString *)fileName;
// What a new record of the vehicle most likely is, entered by the user:
// an event now (to the second), where it happens, driven by them; a
// metered event's reading in their unit of distance; a fill-up of the
// vehicle's fuel, filling the tank, in their unit of volume; a service
// done after the fact, preventive; a trip now, in their unit; money in
// their currency. Its vehicle set last: the vehicle's records, and a list
// of them, have it whole.
- (void)lb_fillInNewOf:(nullable Vehicle *)vehicle by:(nullable User *)user;
// A new record of the kind (its entity's name), so filled in.
+ (Record *)lb_newOfKind:(NSString *)entityName of:(nullable Vehicle *)vehicle by:(nullable User *)user
                inContext:(NSManagedObjectContext *)context;
@end

@class VehicleDriver;
@class Question, Answer;
@interface Inspection (LBProcedures)
// Its answer to the question; nil, none yet.
- (nullable Answer *)lb_answerOf:(Question *)question;
// The same, made where there is none (nothing saved).
- (Answer *)lb_answerTo:(Question *)question;
@end

@interface Asset (LBProcedures)
// The records that concern it (Record concerns Asset): its own, and those
// of each asset fitted in it at their moments, however deep: a battery's
// failure while it was in the power station is the station's too, not one
// from before it was fitted or after it was removed. None deleted.
@property (nonatomic, readonly) NSArray<Record *> *lb_concerningRecords;
// Shared with whoever the email (as typed) names: a user the store has,
// else made (they need not have signed in yet), as a driver of it; where
// it is shared with them already, that driver. Nothing saved; nil, and
// why, for no email or its owner's.
- (nullable VehicleDriver *)lb_shareWithEmail:(nullable NSString *)typed error:(NSError **)error;
@end

// What a question is answered by, as the model names them (AnswerKind).
FOUNDATION_EXPORT NSString *const LBYesOrNo;
FOUNDATION_EXPORT NSString *const LBAnyOf;

@interface NSManagedObject (LBRemoving)
// Why it may not be removed (in use, or kept once saved), as a refusal;
// nil where it may.
@property (nonatomic, readonly, nullable) NSError *lb_whyKept;
// Deleted from its context, with what is part of it.
- (void)lb_remove;
@end

@interface DistanceUnit (LBProcedures)
// The codes of the context's units of the dimension (nil: all), by
// dimension then code.
+ (NSArray<NSString *> *)lb_codesOf:(nullable NSString *)dimension inContext:(NSManagedObjectContext *)context;
@end

@interface ExpenseKind (LBProcedures)
// A new kind of expense of the name.
+ (instancetype)lb_newNamed:(NSString *)name inContext:(NSManagedObjectContext *)context;
@end

@interface Checklist (LBProcedures)
// A new checklist of the user's, of the name, with no questions.
+ (instancetype)lb_newNamed:(NSString *)name of:(nullable User *)user inContext:(NSManagedObjectContext *)context;
// A new yes-or-no question of the text, its last.
- (Question *)lb_addQuestion:(NSString *)text;
@end

@interface Question (LBProcedures)
// A new option of the text, its last.
- (Option *)lb_addOption:(NSString *)text;
// Its place in its checklist and the other question's, swapped.
- (void)lb_swapPlacesWith:(Question *)other;
@end

@interface ExchangeRate (LBProcedures)
// Today's rate (a model day) into the currency, 1 to 1, from euros (from
// dollars into euros).
+ (instancetype)lb_newTodayInto:(NSString *)currency inContext:(NSManagedObjectContext *)context;
@end

@class Vehicle;

@interface NSManagedObjectContext (LBSettling)
// Settling (PROCESSES.md 4): each vehicle's reminders made what entering
// all its events afresh, in order (moment, then id), would make them,
// whatever order they came in or were changed in; without the event given
// (one being discarded). For each schedule, its run: from its first
// reminder, each event of its work closes the reminder open then, if set
// on or before the event's day, and the next is made due from it; past a
// cancelled reminder to its replacement, past one done with no event (as
// a plain DELETE of its event leaves it) to its next, both as they are.
// For a one-off reminder: the first event that may close it. Next reminders
// the run no longer reaches are deleted; those whose source closes
// otherwise are due anew. Where one of those was touched
// (-lb_isTouched), refused (LBProceduresErrorNextReminderTouched) before
// anything is changed, unless force.
- (BOOL)lb_settleVehicles:(NSSet<Vehicle *> *)vehicles without:(nullable Event *)event force:(BOOL)force error:(NSError **)error;
@end

@interface NSManagedObjectContext (LBProcedures)
// Automatic completion: the vehicles of the events the context is about to
// save, added or changed in what makes them do a reminder's work (moment,
// vehicle, distance, kind, checklist, items), settled; a vehicle an event
// moved from too.
// First, what they read: a vehicle's readings from its trips, the stock a
// component change moves, an inspection's answers' work requests
// (condition-based work), and the maker's plans the changes reach
// (docs/CSDP.md, derivations 16 and 17).
// A service changed is refused (LBProceduresErrorRefused) where a failure
// it repaired does not concern its asset (-lb_concerns): one of another
// asset than it and what was fitted in it at the failure (docs/CSDP.md,
// Service repaired Failure).
- (BOOL)lb_completeRemindersOfChangedEvents:(NSError **)error;
// The model's rules before a save: an asset deleted takes its records
// with it (as the model's Cascade did while every record was an asset's),
// a location or a unit its label (LBLabels.h); no code is on both a
// location and a unit (LBTags.h);
// a labour's cost and an item's cost, given without a currency, in their
// service's, and changed with it where they were in the one it had;
// what is derived is worked out and the rules checked, each changed
// object's own and those a change reaches (the generated
// orm_prepareForSave:). NO, and every violation, where one is broken.
- (BOOL)lb_prepareForSave:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
