# Logbook on GNUstep: the server, and its check.
#
# clang, libobjc2, gnustep-make and -base, FreeCoreData (its momc too),
# ODataKit, ORMKit (ORMRuntime, and its ormtool) and RDLKit installed: the
# releases .github/pins.env names (gnustep-release-actions' scripts/deps.sh
# linux unpacks them into /opt/gnustep):
#
#   . /path/to/GNUstep.sh
#   make                     obj/logbook-server, Logbook.momd and
#                            Logbook.ormplans beside it; Logbook.app, the
#                            desktop app
#   make check               the suites (LogbookTests.bundle, XCTest's, by
#                            xctest): the procedures, the stock, the forms and
#                            the imports over stores of their own; the server
#                            run, and asked over HTTP; devices' offline stores
#                            synced through it; the app driven from within
#                            against one (under xvfb-run when there is no
#                            display)
#   make LB_SERVER_ONLY=yes  the server and logbook-import alone
#
# The model is Model/Logbook.orm, and nothing else: ormtool generates from
# it, into obj/Model, the Core Data model (Logbook.xcdatamodeld, which
# coredata-model.make compiles and generates the classes of), the code and
# tables that keep its rules (Constraints/), its listing (Logbook.forml) and
# its forms' contracts (Forms/<Form>.ormform, ORMKit's docs/FORMS.md: the
# fill-up's tab runs RecordFillUp's).
#
# In docker, on ORMKit's image: .tools/gnustep.sh make check
# macOS: Makefile.apple.

ifeq ($(GNUSTEP_MAKEFILES),)
$(error Set GNUSTEP_MAKEFILES (source GNUstep.sh). macOS: make -f Makefile.apple)
endif

include $(GNUSTEP_MAKEFILES)/common.make

CC = clang
OBJC = clang

# What is generated from the model, and what generates it: ORMKit's ormtool,
# installed with its libraries.
LB_MODEL = $(GNUSTEP_OBJ_DIR)/Model
ORMTOOL ?= ormtool
# WorkflowKit's wf-build: the model's processes built (Server/LBWorkflow.h).
WFBUILD ?= wf-build

ifneq ($(LB_SERVER_ONLY),yes)
APP_NAME = Logbook
endif
# The updater's GNUstep half (AppKit/LBUpdater.h); the Apple half is Makefile.apple's.
# The app's sources, the app's and its suites' (coredata-model.make adds the
# model's generated classes to each's own list).
LB_APP_OBJC_FILES = $(filter-out AppKit/LBUpdater-Apple.m,$(wildcard AppKit/*.m)) $(wildcard UDCalendar/*.m) $(wildcard UDQuantity/*.m) $(wildcard UDWorkbench/*.m) $(wildcard Shared/*.m) $(LB_MODEL)/Constraints/LogbookValidation.m
Logbook_OBJC_FILES = $(LB_APP_OBJC_FILES)
Logbook_XCDATAMODELD_FILES = $(LB_MODEL)/Logbook.xcdatamodeld
Logbook_COREDATA_CODEGEN = yes
Logbook_INCLUDE_DIRS = -I$(LB_MODEL)/Constraints -IShared -IAppKit -IUDCalendar -IUDQuantity -IUDWorkbench $(ODATASYNC_INCLUDE_DIRS)
Logbook_OBJCFLAGS = $(ODATAKIT_OBJCFLAGS) -Wall -Wno-unused-parameter
# GSUpdater, the stack's: the app's updates (AppKit/LBUpdater-GNUstep.m).
Logbook_GUI_LIBS += -lORMRuntime $(ODATASYNC_LIBS) -lRDLKitUI -lRDLKit -lGSUpdater -lsqlite3
# The model's forms' contracts (ormtool xforms): each record's, and the
# stock's processes' steps.
LB_FORMS = $(foreach f,RecordFillUp RecordService RecordExpense RecordTrip RecordIncome RecordDocument RecordInspection \
	RecordMeterReading RecordTyreChange RecordTyreSet RecordComponentChange RecordFailure RecordDowntime PlanWorkOrder DoWorkOrder RaiseWorkOrder RequestWork SetUpPlace SetUpCrew AddCrewMember InstallAsset RecordInstallation RaiseJob RaiseJobOrder PlanJob RaisePlaceWorkOrder PlanPlaceWorkOrder DoPlaceWorkOrder EditPurchaseOrder ConfirmPurchaseOrder ReceiveGoods EditSaleOrder ConfirmSaleOrder ShipGoods CountStock ReviewStockCount RequestTransfer MoveStock RequestCustomerReturn ReceiveCustomerReturn RequestSupplierReturn SendSupplierReturn SetUpSchedule ChangeSchedule SetReminder RescheduleReminder CancelReminder MarkReminderDone,$(LB_MODEL)/Forms/$(f).ormform) \
	$(patsubst Model/%.flow,$(LB_MODEL)/Forms/%.ormflow,$(wildcard Model/*.flow))
Logbook_RESOURCE_FILES = AppKit/MainMenu.xib AppKit/MainWindow.xib AppKit/ConnectPanel.xib AppKit/Preferences.xib AppKit/Lists.xib AppKit/StockWindow.xib \
	AppKit/StockItem.xib AppKit/StockSale.xib AppKit/StockPurchase.xib AppKit/StockCount.xib AppKit/WorkOrder.xib AppKit/CatalogSettings.xib AppKit/LabelSettings.xib AppKit/Parts.xib AppKit/TasksWindow.xib AppKit/ImportSummary.xib AppKit/InvenTreeConnect.xib AppKit/NewAsset.xib AppKit/Review.xib AppKit/Maintenance.xib AppKit/Picker.xib AppKit/Job.xib AppKit/Logbook.png $(wildcard Images/GNUstep/*.png) \
	$(LB_MODEL)/Constraints/Logbook.ormplans $(wildcard Reports/*.rdl) $(LB_FORMS)
Logbook_MAIN_MODEL_FILE = MainMenu.xib

TOOL_NAME = logbook-server logbook-import
# logbook-import (Server/LBImportTool.m): another app's export into a
# server's logbook, as the desktop's File > Import… does it; the forms'
# contracts it enters records through beside it, in Forms.
logbook-import_OBJC_FILES = Server/LBImportTool.m Shared/LBImport.m Shared/LBSignIn.m Shared/LBLocalStore.m Shared/LBConflicts.m \
	Shared/LBVehicleSummary.m Shared/LBDisplay.m Shared/LBProcedures.m Shared/LBStockProcedures.m Shared/LBTags.m Shared/LBLabels.m $(LB_MODEL)/Constraints/LogbookValidation.m
logbook-import_XCDATAMODELD_FILES = $(LB_MODEL)/Logbook.xcdatamodeld
logbook-import_COREDATA_CODEGEN = yes
logbook-import_INCLUDE_DIRS = $(logbook-server_INCLUDE_DIRS)
logbook-import_OBJCFLAGS = $(logbook-server_OBJCFLAGS)
logbook-import_TOOL_LIBS += -lORMRuntime $(ODATASYNC_LIBS) -lsqlite3
logbook-server_OBJC_FILES = Server/LBServer.m Server/LBPermissions.m Server/LBActions.m Server/LBStockActions.m Server/LBWorkflow.m \
	Server/LBPrintActions.m Server/LBPrintQueue.m Server/LBLabelReport.m \
	Shared/LBProcedures.m Shared/LBStockProcedures.m Shared/LBPlaces.m Shared/LBTags.m Shared/LBLabels.m \
	$(LB_MODEL)/Constraints/LogbookValidation.m
logbook-server_XCDATAMODELD_FILES = $(LB_MODEL)/Logbook.xcdatamodeld
# Vehicle+CoreDataClass and the rest, generated from the model as it builds,
# as Xcode does (Codegen: Class Definition).
logbook-server_COREDATA_CODEGEN = yes
logbook-server_INCLUDE_DIRS = -I$(LB_MODEL)/Constraints -IShared $(ODATASYNC_INCLUDE_DIRS)
logbook-server_OBJCFLAGS = $(ODATAKIT_OBJCFLAGS) -Wall -Wno-unused-parameter
# RDLKit, and gnustep-gui under it: the labels it prints (Server/LBLabelReport.h).
logbook-server_NEEDS_GUI = yes
logbook-server_TOOL_LIBS += -lORMRuntime $(ODATASYNC_LIBS) -lWorkflowKitOData -lWorkflowKit -lRDLKit -lgnustep-gui
# The server opens FreeCoreData's SQL stores with dlopen: dlfcn-win32 on
# Windows, which names their DLLs its own way.
ifneq ($(filter mingw% windows%,$(GNUSTEP_TARGET_OS)),)
logbook-server_TOOL_LIBS += -ldl
logbook-server_CPPFLAGS += '-DLB_STORE_LIBRARY_FORMAT=@"%@-0.dll"'
endif

# The suites: one XCTest bundle (Tests/LBTestCase.h), as ORMKit's are, run by
# tools-xctest's xctest; the model (coredata-model.make), its tables, the
# forms' contracts and the fixtures in its resources.
BUNDLE_NAME = LogbookTests
LogbookTests_OBJC_FILES = Tests/LBTestCase.m Tests/LBProceduresTests.m Tests/LBStockTests.m Tests/LBFormTests.m \
	Tests/LBImportTests.m Tests/LBSyncTests.m \
	Shared/LBIndicators.m Shared/LBProcedures.m Shared/LBPlanned.m Shared/LBStockProcedures.m Shared/LBStockDisplay.m Shared/LBShelves.m Shared/LBTags.m Shared/LBLabels.m Shared/LBPlaces.m \
	Shared/LBVehicleSummary.m Shared/LBDisplay.m Shared/LBImport.m Shared/LBLocalStore.m Shared/LBConflicts.m \
	Shared/LBMaintenance.m Shared/LBWorkOrderSteps.m Shared/LBTasks.m Shared/LBServerCalls.m Shared/LBJobLists.m Shared/LBPlaceLists.m \
	Shared/LBWorkRequests.m Shared/LBOrdersChange.m Shared/LBDueTogether.m Shared/LBAssetDetails.m \
	$(LB_MODEL)/Constraints/LogbookValidation.m
LogbookTests_XCDATAMODELD_FILES = $(LB_MODEL)/Logbook.xcdatamodeld
LogbookTests_COREDATA_CODEGEN = yes
LogbookTests_INCLUDE_DIRS = $(logbook-server_INCLUDE_DIRS) -ITests
LogbookTests_OBJCFLAGS = $(logbook-server_OBJCFLAGS)
LogbookTests_BUNDLE_LIBS += -lORMRuntime $(ODATASYNC_LIBS) -lsqlite3 -lXCTest -ldispatch
LogbookTests_RESOURCE_FILES = $(LB_MODEL)/Constraints/Logbook.ormplans
# Another app's exports, the import suite's; a receipt's photo, the sync suite's.
LB_FIXTURES = Tests/drivvo-export.csv Tests/maintrack-store.sql Tests/inventree Tests/receipt-photo.jpg
# The suites that need no server; the others are run by the scripts that
# start one (Tests/form-check.sh, Tests/sync-check.sh).
LB_LOCAL_SUITES = LBProceduresTests,LBStockTests,LBFormTests,LBImportTests
XCTEST ?= xctest

# The app's suites (Tests/LBAppTests.m), as ORMKit's designer's are: the
# app's sources (but main.m) and resources in the bundle, run in xctest's
# process, under X; each test starts a server of its own (Tests/app-check.sh).
ifneq ($(LB_SERVER_ONLY),yes)
BUNDLE_NAME += LogbookAppTests
LogbookAppTests_OBJC_FILES = $(filter-out AppKit/main.m,$(LB_APP_OBJC_FILES)) Tests/LBTestCase.m Tests/LBUnseen.m Tests/LBAppTests.m
LogbookAppTests_XCDATAMODELD_FILES = $(LB_MODEL)/Logbook.xcdatamodeld
LogbookAppTests_COREDATA_CODEGEN = yes
LogbookAppTests_INCLUDE_DIRS = $(Logbook_INCLUDE_DIRS) -ITests
LogbookAppTests_OBJCFLAGS = $(Logbook_OBJCFLAGS)
LogbookAppTests_BUNDLE_LIBS += $(Logbook_GUI_LIBS) -lXCTest -ldispatch
LogbookAppTests_NEEDS_GUI = yes
LogbookAppTests_RESOURCE_FILES = $(Logbook_RESOURCE_FILES)
endif
LB_APP_SUITES = LBLogbookAppTests,LBStockAppTests

include $(GNUSTEP_MAKEFILES)/coredata-model.make
-include GNUmakefile.preamble
ifneq ($(LB_SERVER_ONLY),yes)
include $(GNUSTEP_MAKEFILES)/application.make
endif
include $(GNUSTEP_MAKEFILES)/tool.make
include $(GNUSTEP_MAKEFILES)/bundle.make
-include GNUmakefile.postamble

# The model's outputs generated from the model where it, or ormtool, is
# newer. What reads them waits for this:
# coredata-model.make compiles the Core Data model, and generates its
# classes, before any target builds. (A rule of ours before that file
# would be make's default goal: they are all here, after it.)
.PHONY: lb-model
lb-model:
	@ormtool=$$(command -v $(ORMTOOL)) || { echo "no ormtool: ORMKit's release, installed (.github/pins.env)"; exit 1; }; \
	if [ ! -e $(LB_MODEL)/.made ] || [ Model/Logbook.orm -nt $(LB_MODEL)/.made ] || [ -n "$$(find Model -name '*.flow' -newer $(LB_MODEL)/.made)" ] || [ $$ormtool -nt $(LB_MODEL)/.made ]; then \
	  echo "Generating $(LB_MODEL) from Model/Logbook.orm"; \
	  rm -rf $(LB_MODEL) && mkdir -p $(LB_MODEL) && \
	  $(ORMTOOL) coredata Model/Logbook.orm \
	    $(LB_MODEL)/Logbook.xcdatamodeld Logbook --validation $(LB_MODEL)/Constraints >$(LB_MODEL)/mapping.txt && \
	  $(ORMTOOL) forml Model/Logbook.orm \
	    $(LB_MODEL)/Logbook.forml && \
	  $(ORMTOOL) xforms Model/Logbook.orm \
	    $(LB_MODEL)/Forms/ $(foreach f,$(wildcard Model/*.flow),--flow $(f)) >$(LB_MODEL)/forms.txt && \
	  touch $(LB_MODEL)/.made; \
	fi
# Generated by the make run first; the targets' own makes, which gnustep-make
# runs inside it, find them made.
LB_GENERATED = $(LB_MODEL)/Logbook.xcdatamodeld $(LB_MODEL)/Constraints/LogbookValidation.m \
	$(LB_MODEL)/Constraints/Logbook.ormplans $(LB_FORMS)
ifeq ($(MAKELEVEL),0)
$(LB_GENERATED): lb-model
	@:
_cd-codegen: lb-model
else
$(LB_GENERATED): ;
endif

before-all:: lb-model

# The server finds its model, tables and permissions beside itself; the
# permissions checked against the model by ODataKit's odatakit-permissions
# (installed with its libraries).
ODATAKIT_PERMISSIONS ?= odatakit-permissions
after-all::
	rm -rf obj/Logbook.momd && momc $(LB_MODEL)/Logbook.xcdatamodeld obj/Logbook.momd
	cp $(LB_MODEL)/Constraints/Logbook.ormplans obj/
	$(ODATAKIT_PERMISSIONS) check obj/Logbook.momd Server/Logbook.permissions.plist
	cp Server/Logbook.permissions.plist Server/Label.rdl Server/LabelTall.rdl obj/
	rm -rf obj/Forms && mkdir -p obj/Forms && cp $(LB_MODEL)/Forms/*.ormform obj/Forms/
	mkdir -p LogbookTests.bundle/Resources/Forms LogbookTests.bundle/Resources/fixtures
	cp $(LB_MODEL)/Forms/*.ormform LogbookTests.bundle/Resources/Forms/
	cp -R $(LB_FIXTURES) LogbookTests.bundle/Resources/fixtures/
ifneq ($(LB_SERVER_ONLY),yes)
	mkdir -p LogbookAppTests.bundle/Resources/Forms LogbookAppTests.bundle/Resources/fixtures
	cp $(LB_MODEL)/Forms/*.ormform LogbookAppTests.bundle/Resources/Forms/
	cp -R $(LB_FIXTURES) LogbookAppTests.bundle/Resources/fixtures/
endif

# Installed, the server finds them beside itself too (logbook-server.exe
# on Windows).
LB_SERVER_FILES = Logbook.momd Logbook.ormplans Logbook.permissions.plist Logbook.wfdeployment Label.rdl LabelTall.rdl Forms
after-install::
	@server=$$(find "$(GNUSTEP_TOOLS)" -type f \( -name logbook-server -o -name logbook-server.exe \) -perm -u+x | head -n 1); \
	  [ -n "$$server" ] || { echo "install: no logbook-server under $(GNUSTEP_TOOLS)"; exit 1; }; \
	  for f in $(LB_SERVER_FILES); do \
	    rm -rf "$$(dirname "$$server")/$$f" && cp -R obj/$$f "$$(dirname "$$server")/" || exit 1; \
	  done

# The app, under X: xvfb-run where there is no display.
XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))

# The model's processes (Model/*.bpmn), with the model and the flow they
# import, whose entries their tasks are done with (ormkit:flow:, WorkflowKit's
# WFModelForms; the app's views show the screens), built and checked as the
# server deploys them: Logbook.wfdeployment beside it.
after-all:: obj/Logbook.wfdeployment
obj/Logbook.wfdeployment: Model/Logbook.orm $(wildcard Model/*.flow) $(wildcard Model/*.bpmn)
	rm -rf obj/processes $@ && mkdir -p obj/processes
	cp Model/Logbook.orm Model/*.bpmn Model/*.flow obj/processes/
	$(WFBUILD) -name Logbook -o $@ obj/processes

check:: all
	for f in Model/*.flow; do $(ORMTOOL) flow Model/Logbook.orm $$f || exit 1; done
	python3 Tests/contract-check.py $(LB_MODEL)/Forms AppKit/MainWindow.xib AppKit/StockPurchase.xib AppKit/StockSale.xib AppKit/StockCount.xib AppKit/StockItem.xib AppKit/WorkOrder.xib AppKit/Maintenance.xib AppKit/Job.xib
	python3 Tests/hig-check.py AppKit/*.xib
	Tests/bundle-check.sh Logbook.app/Resources $(LB_MODEL)/Forms
	$(XCTEST) -XCTest $(LB_LOCAL_SUITES) LogbookTests.bundle
	Tests/form-check.sh obj/logbook-server $(XCTEST) -XCTest LBFormServiceTests LogbookTests.bundle
	Tests/import-check.sh obj/logbook-server obj/logbook-import Tests/drivvo-export.csv
	python3 Tests/serve-and-check.py obj/logbook-server
	python3 Tests/process-check.py obj/logbook-server
	python3 Tests/roles-check.py obj/logbook-server
	python3 Tests/print-check.py obj/logbook-server
	Tests/sync-check.sh obj/logbook-server $(XCTEST) -XCTest LBSyncTests LogbookTests.bundle
ifneq ($(LB_SERVER_ONLY),yes)
	$(XVFB) Tests/app-check.sh obj/logbook-server $(XCTEST) -XCTest $(LB_APP_SUITES) LogbookAppTests.bundle
endif
