"
Verifies root-model-scoped undo/redo filtering, busy-undo suppression of non-undo model announcements, self-initiated reaction suppression, and editor-close observation in OPSimulationDiagramWatcher.
"
Class {
	#name : 'OPSimulationDiagramWatcherTest',
	#superclass : 'TestCase',
	#instVars : [
		'project',
		'projectController',
		'rootModel',
		'otherModel',
		'workbenchAnnouncer',
		'editor',
		'diagramController',
		'watcher'
	],
	#category : 'OpenPonk-Simulation-Tests-Simulation',
	#package : 'OpenPonk-Simulation-Tests',
	#tag : 'Simulation'
}

{ #category : 'running' }
OPSimulationDiagramWatcherTest >> setUp [

	super setUp.
	rootModel := OPTestSimulationModel named: 'Watched Model'.
	otherModel := OPTestSimulationModel named: 'Other Model'.
	project := OPProject named: 'Watcher Test Project'.
	project
		addModel: rootModel;
		addModel: otherModel.
	projectController := OPProjectController forProject: project.
	workbenchAnnouncer := Announcer new.
	editor := Object new.
	diagramController := OPTestDiagramController new.
	projectController addDiagramController: diagramController.
	diagramController
		canvasPresenter: OPHeadlessCanvasPresenter new;
		diagramElement: (OPOpenPonkDiagram forModelElement: rootModel);
		model: rootModel;
		editor: editor;
		workbenchAnnouncer: workbenchAnnouncer.
	watcher := OPSimulationDiagramWatcher on: diagramController
]

{ #category : 'running' }
OPSimulationDiagramWatcherTest >> tearDown [

	watcher ifNotNil: [ watcher stop ].
	watcher := nil.
	diagramController := nil.
	editor := nil.
	workbenchAnnouncer := nil.
	projectController := nil.
	project := nil.
	rootModel := nil.
	otherModel := nil.
	super tearDown
]

{ #category : 'tests' }
OPSimulationDiagramWatcherTest >> testEditorClosedMatchingAndStopCleanup [

	| closedCount otherEditor |
	closedCount := 0.
	otherEditor := Object new.
	watcher
		onEditorClosed: [ closedCount := closedCount + 1 ];
		start.

	workbenchAnnouncer announce: (OPEditorClosed new
			 editor: otherEditor;
			 yourself).
	self assert: closedCount equals: 0.

	workbenchAnnouncer announce: (OPEditorClosed new
			 editor: editor;
			 yourself).
	self assert: closedCount equals: 1.

	watcher stop.
	self deny: watcher isWatching description: 'Watcher must report not watching after stop'.
	workbenchAnnouncer announce: (OPEditorClosed new
			 editor: editor;
			 yourself).
	rootModel changed.
	self assert: closedCount equals: 1.
	self
		deny: (projectController undoManager announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == watcher ])
		description: 'Stop must unsubscribe watcher from undoManager announcer'.
	self
		deny: (rootModel announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == watcher ])
		description: 'Stop must unsubscribe watcher from diagram model announcer'.
	self
		deny: (workbenchAnnouncer subscriptions subscriptions anySatisfy: [ :each | each subscriber == watcher ])
		description: 'Stop must unsubscribe watcher from workbench announcer'
]

{ #category : 'tests' }
OPSimulationDiagramWatcherTest >> testNonUndoModelAnnouncementsTriggerAndRespectBusyUndoAndSuppression [

	| modelChangeCount rootViewModel |
	modelChangeCount := 0.
	watcher
		onModelChanged: [ modelChangeCount := modelChangeCount + 1 ];
		start.

	rootModel changed.
	self assert: modelChangeCount equals: 1.

	rootModel announce: (OPModelContentReplaced model: rootModel).
	self assert: modelChangeCount equals: 2.

	rootViewModel := projectController viewModelRegistry viewModelFor: rootModel.
	watcher withoutModelChangeReactionDo: [
			rootModel changed.
			projectController undoManager execute: (OPPropertyChangeCommand
					 viewModel: rootViewModel
					 selector: #name:
					 oldValue: rootModel name
					 newValue: 'Suppressed Name') ].
	self assert: modelChangeCount equals: 2.

	projectController undoManager inTransaction: [
			projectController undoManager execute: (OPPropertyChangeCommand
					 viewModel: rootViewModel
					 selector: #name:
					 oldValue: rootModel name
					 newValue: 'Transaction Name').
			rootModel changed ].
	self assert: modelChangeCount equals: 3
]

{ #category : 'tests' }
OPSimulationDiagramWatcherTest >> testNotifiesOnElementRenderedAndStopsAfterStop [

	| renderedControllers firstController secondController |
	renderedControllers := OrderedCollection new.
	firstController := Object new.
	secondController := Object new.
	watcher onElementRendered: [ :controller | renderedControllers add: controller ].

	watcher start.
	diagramController announcer announce: (OPDiagramElementRendered controller: firstController).
	self assert: renderedControllers equals: (OrderedCollection with: firstController).

	watcher stop.
	diagramController announcer announce: (OPDiagramElementRendered controller: secondController).
	self assert: renderedControllers equals: (OrderedCollection with: firstController)
]

{ #category : 'tests' }
OPSimulationDiagramWatcherTest >> testReplacingControllerAndNilControllerAreSafe [

	| otherController closedCount |
	closedCount := 0.
	watcher onEditorClosed: [ closedCount := closedCount + 1 ].
	watcher handleEditorClosed: (OPEditorClosed new
			 editor: editor;
			 yourself).
	self assert: closedCount equals: 0.

	watcher start.
	watcher diagramController: diagramController.
	self assert: watcher isWatching description: 'Assigning same diagramController must keep watcher active'.

	otherController := OPTestDiagramController new.
	watcher diagramController: otherController.
	self deny: watcher isWatching description: 'Replacing controller on active watcher must stop watching previous controller'.
	self assert: watcher diagramController identicalTo: otherController.

	watcher diagramController: nil.
	watcher start.
	self deny: watcher isWatching description: 'Watcher with nil controller must not start watching'.
	self assert: watcher diagramModel isNil description: 'Watcher with nil controller must answer nil diagramModel'.
	self assert: watcher undoManager isNil description: 'Watcher with nil controller must answer nil undoManager'
]

{ #category : 'tests' }
OPSimulationDiagramWatcherTest >> testUndoRedoFilteringScopesToRootModelAndIgnoresLayoutOrClearCommands [

	| modelChangeCount rootViewModel otherViewModel nonModelCommand |
	modelChangeCount := 0.
	watcher
		onModelChanged: [ modelChangeCount := modelChangeCount + 1 ];
		start.

	self assert: watcher isWatching description: 'Watcher must report watching after start'.
	self assert: watcher diagramController identicalTo: diagramController.
	self assert: watcher diagramModel identicalTo: rootModel.
	self assert: watcher undoManager identicalTo: projectController undoManager.

	rootViewModel := projectController viewModelRegistry viewModelFor: rootModel.
	otherViewModel := projectController viewModelRegistry viewModelFor: otherModel.

	projectController undoManager execute: (OPPropertyChangeCommand
			 viewModel: otherViewModel
			 selector: #name:
			 oldValue: 'Other Model'
			 newValue: 'Renamed Other').
	self assert: modelChangeCount equals: 0.

	nonModelCommand := Mock new.
	(nonModelCommand stub affectsRootModel: Any) willReturn: false.
	nonModelCommand stub execute willReturn: nil.
	projectController undoManager execute: nonModelCommand.
	self assert: modelChangeCount equals: 0.

	projectController undoManager clear.
	self assert: modelChangeCount equals: 0.

	projectController undoManager execute: (OPPropertyChangeCommand
			 viewModel: rootViewModel
			 selector: #name:
			 oldValue: 'Watched Model'
			 newValue: 'Renamed Watched').
	self assert: modelChangeCount equals: 1.

	projectController undoManager undo.
	self assert: modelChangeCount equals: 2.

	projectController undoManager redo.
	self assert: modelChangeCount equals: 3
]
