"
Headless unit tests verifying lifecycle, reload, editor-close handling, delay persistence, and UI-safe dispatch in OPSimulationSession.
"
Class {
	#name : 'OPSimulationSessionTest',
	#superclass : 'TestCase',
	#instVars : [
		'rootModel',
		'firstElement',
		'secondElement',
		'editor',
		'workbenchAnnouncer',
		'diagramController',
		'elementController',
		'session'
	],
	#category : 'OpenPonk-Simulation-Tests-Simulation',
	#package : 'OpenPonk-Simulation-Tests',
	#tag : 'Simulation'
}

{ #category : 'running' }
OPSimulationSessionTest >> setUp [

	| project diagram projectController plugin |
	super setUp.
	OPPluginRegistry setDefault: (OPPluginRegistry new
			 add: OPTestPlugin new;
			 yourself).
	rootModel := OPTestSimulationModel new
		             name: 'Session Model';
		             yourself.
	firstElement := OPTestSimulationModel new
		                name: 'First';
		                yourself.
	secondElement := OPTestSimulationModel new
		                 name: 'Second';
		                 yourself.
	rootModel
		add: firstElement;
		add: secondElement.
	project := OPProject named: 'Simulation Session Test'.
	project addModel: rootModel.
	diagram := OPOpenPonkDiagram forModelElement: rootModel.
	project addDiagram: diagram.
	projectController := OPProjectController forProject: project.
	plugin := OPPluginRegistry default plugins detect: [ :eachPlugin | eachPlugin isKindOf: OPTestPlugin ].
	editor := OPEditor on: plugin.
	workbenchAnnouncer := Announcer new.
	diagramController := OPTestDiagramController new.
	projectController addDiagramController: diagramController.
	diagramController
		editor: editor;
		workbenchAnnouncer: workbenchAnnouncer;
		canvasPresenter: OPHeadlessCanvasPresenter new;
		diagramElement: diagram;
		model: rootModel.
	elementController := OPTestEntityController new
		                     diagramController: diagramController;
		                     model: firstElement;
		                     yourself
]

{ #category : 'running' }
OPSimulationSessionTest >> tearDown [

	session ifNotNil: [ session close ].
	OPPluginRegistry resetDefault.
	session := nil.
	elementController := nil.
	diagramController := nil.
	workbenchAnnouncer := nil.
	editor := nil.
	secondElement := nil.
	firstElement := nil.
	rootModel := nil.
	super tearDown
]

{ #category : 'tests' }
OPSimulationSessionTest >> testActionsResetSaveStepElementAndDispatchedRepeat [

	| resetCount stepCount runningStates dispatchCalls firstStepDone |
	resetCount := 0.
	stepCount := 0.
	runningStates := OrderedCollection new.
	dispatchCalls := 0.
	firstStepDone := Semaphore new.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock |
				dispatchCalls := dispatchCalls + 1.
				aBlock value ];
		onReset: [ resetCount := resetCount + 1 ];
		onStepped: [ :event |
				stepCount := stepCount + 1.
				stepCount = 1 ifTrue: [ firstStepDone signal ] ];
		onRunningStateChanged: [ :running | runningStates add: running ];
		start.

	session saveState.
	self assert: session diagramSimulator saveStateCount equals: 2.

	session reset.
	self assert: session diagramSimulator loadStateCount equals: 1.
	self assert: resetCount equals: 1.

	session stepElementController: elementController.
	self assert: (session diagramSimulator simulatorOf: firstElement) stepCount equals: 1.

	stepCount := 0.
	firstStepDone := Semaphore new.
	session delay: 5000.
	session diagramSimulator addAction: [ :item | item step ].
	session togglePlayPause.
	self assert: session isRunning description: 'togglePlayPause must start running simulation'.
	self deny: (firstStepDone waitTimeoutSeconds: 2) description: 'First repeated step must execute via uiDispatcher'.
	self assert: dispatchCalls >= 1 description: 'Repeated step must run through session uiDispatcher'.

	session togglePlayPause.
	self deny: session isRunning description: 'Second togglePlayPause must stop running simulation'.
	self assert: runningStates asArray equals: #( true false )
]

{ #category : 'tests' }
OPSimulationSessionTest >> testCloseOnEditorClosedUnsubscribesAndIsIdempotent [

	| closedCount otherEditor |
	closedCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onClosed: [ closedCount := closedCount + 1 ];
		start.
	self assert: session isActive description: 'Started simulation session must report active'.

	otherEditor := OPEditor on: (OPPluginRegistry default plugins detect: [ :eachPlugin | eachPlugin isKindOf: OPTestPlugin ]).
	workbenchAnnouncer announce: (OPEditorClosed on: otherEditor).
	self assert: session isActive description: 'Closing an unrelated editor must not close this session'.
	self assert: closedCount equals: 0.

	workbenchAnnouncer announce: (OPEditorClosed on: editor).
	self deny: session isActive description: 'Closing the owning editor must close the simulation session'.
	self assert: closedCount equals: 1.
	self assert: session diagramSimulator identicalTo: nil.
	self
		deny: (rootModel announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == session ])
		description: 'Closing session must unsubscribe from diagram model'.
	self
		deny: (workbenchAnnouncer subscriptions subscriptions anySatisfy: [ :each | each subscriber == session ])
		description: 'Closing session must unsubscribe from workbench announcer'.

	session close.
	self assert: closedCount equals: 1
]

{ #category : 'tests' }
OPSimulationSessionTest >> testDefaultUiDispatcherExecutesOnUiThreadAndCancelsPendingWaits [

	| executedOnUi done inlineOnUi uiDone |
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	executedOnUi := false.
	done := Semaphore new.
	[
		session uiDispatcher value: [
				executedOnUi := UIManager default uiProcess isNil or: [ Processor activeProcess == UIManager default uiProcess ].
				done signal ] ] fork.
	self
		deny: (self waitForSemaphore: done timeoutMilliseconds: 2000)
		description: 'Default UI dispatcher must execute deferred block on UI process'.
	self assert: executedOnUi description: 'Deferred block must run on the UI process when one is active'.

	inlineOnUi := false.
	uiDone := Semaphore new.
	UIManager default defer: [
			session uiDispatcher value: [ inlineOnUi := true ].
			uiDone signal ].
	self
		deny: (self waitForSemaphore: uiDone timeoutMilliseconds: 2000)
		description: 'Default UI dispatcher invoked on UI process must run inline without deadlocking'.
	self assert: inlineOnUi description: 'Block dispatched from UI process must execute inline'.

	session start.
	(session instVarNamed: #pendingStepSemaphores) add: Semaphore new.
	session pause.
	self assertEmpty: (session instVarNamed: #pendingStepSemaphores)
]

{ #category : 'tests' }
OPSimulationSessionTest >> testInactiveSessionAndUnattachedControllerHandleModelAndUndoEventsSafely [

	| unattachedSession detachedControllerSession |
	unattachedSession := OPSimulationSession new.
	self assert: unattachedSession undoManager identicalTo: nil.
	unattachedSession unsubscribeFromDiagram.

	detachedControllerSession := OPSimulationSession
		                             diagramController: OPTestDiagramController new
		                             simulatorClass: OPTestSimulationDiagramSimulator.
	self assert: detachedControllerSession undoManager identicalTo: nil.

	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session handleModelAnnouncement: (OPModelChanged model: rootModel).
	session handleUndoRedoChanged: (OPUndoRedoChanged command: OPPropertyChangeCommand new).
	self deny: session isActive description: 'Inactive session must ignore model and undo announcements without activating'.
	self assert: session diagramSimulator identicalTo: nil
]

{ #category : 'tests' }
OPSimulationSessionTest >> testPlayWaitsForStepCompletionWaiterBeyondDelayAndPauseUnblocks [

	| stepCount firstStepStarted secondStepReached releaseVisualBarrier cancelCount |
	stepCount := 0.
	cancelCount := 0.
	firstStepStarted := Semaphore new.
	secondStepReached := Semaphore new.
	releaseVisualBarrier := Semaphore new.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		delay: 20;
		onCancelVisuals: [
				cancelCount := cancelCount + 1.
				releaseVisualBarrier signal ];
		stepCompletionWaiter: [ releaseVisualBarrier wait ];
		onStepped: [ :event |
				stepCount := stepCount + 1.
				stepCount = 1 ifTrue: [ firstStepStarted signal ].
				stepCount = 2 ifTrue: [ secondStepReached signal ] ];
		start.
	session diagramSimulator addAction: [ :item | item step ].

	session play.
	self deny: (firstStepStarted waitTimeoutSeconds: 2) description: 'First step must execute promptly'.
	self
		assert: (secondStepReached waitTimeoutMilliseconds: 80)
		description: 'Second step must wait until visual completion waiter returns even beyond delay'.
	self assert: stepCount equals: 1.

	releaseVisualBarrier signal.
	self deny: (secondStepReached waitTimeoutSeconds: 2) description: 'Second step must run once visual animation completes'.

	session pause.
	self deny: session isRunning description: 'Pause must stop playback even while waiting for visual completion'.
	self assert: cancelCount >= 1 description: 'Pause must invoke onCancelVisuals to release visual barriers'
]

{ #category : 'tests' }
OPSimulationSessionTest >> testReloadPreservesDelayAndRebuildsSimulatorOnModelChildrenChanged [

	| willReloadCount reloadedCount initialSimulator thirdElement |
	willReloadCount := 0.
	reloadedCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onWillReload: [ willReloadCount := willReloadCount + 1 ];
		onReloaded: [ reloadedCount := reloadedCount + 1 ];
		start.
	session delay: 250.
	initialSimulator := session diagramSimulator.
	self assert: initialSimulator delay equals: 250.

	thirdElement := OPTestSimulationModel new
		                name: 'Third';
		                yourself.
	rootModel add: thirdElement.
	self assert: willReloadCount equals: 1.
	self assert: reloadedCount equals: 1.
	self deny: session diagramSimulator identicalTo: initialSimulator.
	self assert: session diagramSimulator elements size equals: 3.
	self assert: session diagramSimulator delay equals: 250
]

{ #category : 'tests' }
OPSimulationSessionTest >> testSaveStateInvokesCancelVisualsAndStateSavedCallbacks [

	| cancelCount savedCount |
	cancelCount := 0.
	savedCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		onCancelVisuals: [ cancelCount := cancelCount + 1 ];
		onStateSaved: [ savedCount := savedCount + 1 ];
		start.

	session saveState.
	self assert: cancelCount equals: 1.
	self assert: savedCount equals: 1.
	self assert: session diagramSimulator saveStateCount equals: 2.

	session close.
	session saveState.
	self assert: cancelCount equals: 3.
	self assert: savedCount equals: 1
]

{ #category : 'tests' }
OPSimulationSessionTest >> testStepActionCallbackIdempotentStartInactiveReloadAndMetadata [

	| actionEvents stepEvents firstSimulator |
	actionEvents := OrderedCollection new.
	stepEvents := OrderedCollection new.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onAction: [ :event | actionEvents add: event ];
		onStepped: [ :event | stepEvents add: event ].

	self assert: session diagramController identicalTo: diagramController.
	self assert: session simulatorClass identicalTo: OPTestSimulationDiagramSimulator.
	session reload.
	session stepElementController: elementController.
	self assert: session diagramSimulator identicalTo: nil.

	session start.
	firstSimulator := session diagramSimulator.
	session start.
	self assert: session diagramSimulator identicalTo: firstSimulator.

	firstSimulator addAction: [ :item | item step ].
	(firstSimulator simulatorOf: firstElement) addAction: [ :item |  ].
	session step.
	self assert: stepEvents size equals: 1.
	self assert: actionEvents size equals: 1.
	self assert: actionEvents first simulator identicalTo: (firstSimulator simulatorOf: firstElement)
]

{ #category : 'tests' }
OPSimulationSessionTest >> testStepInvokesWillStepAndStepElementControllerAnnouncesStepped [

	| willStepCount steppedEvents |
	willStepCount := 0.
	steppedEvents := OrderedCollection new.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onWillStep: [ willStepCount := willStepCount + 1 ];
		onStepped: [ :event | steppedEvents add: event ];
		start.
	session diagramSimulator addAction: [ :item | item step ].

	session step.
	self assert: willStepCount equals: 1.
	self assert: steppedEvents size equals: 1.

	session stepElementController: elementController.
	self assert: willStepCount equals: 2.
	self assert: steppedEvents size equals: 2
]

{ #category : 'tests' }
OPSimulationSessionTest >> testSteppedSessionMarksStaleBlocksActionsAndRecoversViaReloadOrReset [

	| staleEvents reloadedCount initialSimulator stepBefore |
	staleEvents := OrderedCollection new.
	reloadedCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onStaleStateChanged: [ :isStale | staleEvents add: isStale ];
		onReloaded: [ reloadedCount := reloadedCount + 1 ];
		start.
	self deny: session hasStepped description: 'Fresh session must start unstepped'.
	self deny: session isStale description: 'Fresh session must not start stale'.

	"Unstepped property edit auto-reloads silently without becoming stale"
	firstElement name: 'First Renamed'.
	self assert: reloadedCount equals: 1.
	self deny: session isStale description: 'Editing while unstepped must auto-reload rather than mark stale'.
	self assertEmpty: staleEvents.

	"Stepping sets hasStepped; subsequent edit marks stale and blocks stepping/play/saveState"
	session diagramSimulator addAction: [ :item | item step ].
	session step.
	self assert: session hasStepped description: 'Stepping must mark session as stepped'.
	initialSimulator := session diagramSimulator.
	stepBefore := (initialSimulator simulatorOf: firstElement) stepCount.

	firstElement name: 'Edited After Step'.
	self assert: session isStale description: 'Editing after stepping must mark session stale'.
	self assert: reloadedCount equals: 1.
	self assert: staleEvents asArray equals: #( true ).

	"Second edit while already stale does not duplicate stale notification"
	secondElement name: 'Second Edited'.
	self assert: staleEvents asArray equals: #( true ).

	"Step, stepElementController:, play, and saveState are all blocked while stale"
	session step.
	session stepElementController: elementController.
	session play.
	session saveState.
	self deny: session isRunning description: 'Play must be blocked while session is stale'.
	self assert: (initialSimulator simulatorOf: firstElement) stepCount equals: stepBefore.
	self assert: initialSimulator saveStateCount equals: 1.

	"Reset while stale reloads simulator and clears stale state"
	session reset.
	self deny: session isStale description: 'Resetting a stale session must reload and clear stale state'.
	self deny: session hasStepped description: 'Reloaded session must reset hasStepped to false'.
	self deny: session diagramSimulator identicalTo: initialSimulator.
	self assert: reloadedCount equals: 2.
	self assert: staleEvents asArray equals: #( true false ).

	"OPModelContentReplaced marks stepped session stale and explicit reload clears it"
	session diagramSimulator addAction: [ :item | item step ].
	session step.
	rootModel announcer announce: (OPModelContentReplaced model: rootModel).
	self assert: session isStale description: 'OPModelContentReplaced after stepping must mark session stale'.
	session reload.
	self deny: session isStale description: 'Explicit reload must clear stale state'.
	self deny: session hasStepped description: 'Explicit reload must clear hasStepped'.

	"Saving state resets hasStepped so subsequent edit auto-reloads cleanly"
	session diagramSimulator addAction: [ :item | item step ].
	session step.
	self assert: session hasStepped description: 'Stepping must set hasStepped before saveState'.
	session saveState.
	self deny: session hasStepped description: 'Saving state must return session to unstepped baseline'.
	firstElement name: 'After Save'.
	self deny: session isStale description: 'Edit after saveState must auto-reload rather than mark stale'.
	self assert: reloadedCount equals: 4
]

{ #category : 'tests' }
OPSimulationSessionTest >> testUndoTransactionCoalescesToSingleReloadAndIgnoresNonModelClearAndOtherRootModel [

	| projectController undoManager otherRoot otherChild otherChildViewModel firstViewModel secondViewModel willReloadCount reloadedCount |
	projectController := diagramController projectController.
	undoManager := projectController undoManager.
	otherRoot := OPTestSimulationModel new
		             name: 'Other Model';
		             yourself.
	otherChild := OPTestSimulationModel new
		              name: 'Other Child';
		              yourself.
	otherRoot add: otherChild.
	projectController project addModel: otherRoot.
	firstViewModel := projectController viewModelRegistry viewModelFor: firstElement.
	secondViewModel := projectController viewModelRegistry viewModelFor: secondElement.
	otherChildViewModel := projectController viewModelRegistry viewModelFor: otherChild.

	willReloadCount := 0.
	reloadedCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onWillReload: [ willReloadCount := willReloadCount + 1 ];
		onReloaded: [ reloadedCount := reloadedCount + 1 ];
		start.

	"Multi-command transaction fires exactly one reload after completion"
	undoManager inTransactionLabeled: 'Batch edit' do: [
			undoManager execute: (OPPropertyChangeCommand
					 viewModel: firstViewModel
					 selector: #name
					 oldValue: 'First'
					 newValue: 'First-1').
			undoManager execute: (OPPropertyChangeCommand
					 viewModel: secondViewModel
					 selector: #name
					 oldValue: 'Second'
					 newValue: 'Second-1') ].
	self assert: willReloadCount equals: 1.
	self assert: reloadedCount equals: 1.

	"Standalone execute fires exactly one reload (no double notification from model changed + undo changed)"
	undoManager execute: (OPPropertyChangeCommand
			 viewModel: firstViewModel
			 selector: #name
			 oldValue: 'First-1'
			 newValue: 'First-2').
	self assert: willReloadCount equals: 2.
	self assert: reloadedCount equals: 2.

	"Undo and redo each fire exactly one reload"
	undoManager undo.
	self assert: reloadedCount equals: 3.
	undoManager redo.
	self assert: reloadedCount equals: 4.

	"Non-model commands, project rename, unrelated root model edits, and undo clear do not reload"
	undoManager execute: (OPRenameProjectCommand project: projectController project newName: 'Renamed Project').
	undoManager record: OPChangeBoundsCommand new.
	undoManager execute: (OPPropertyChangeCommand
			 viewModel: otherChildViewModel
			 selector: #name
			 oldValue: 'Other Child'
			 newValue: 'Other Child Updated').
	undoManager clear.
	self assert: willReloadCount equals: 4.
	self assert: reloadedCount equals: 4
]

{ #category : 'tests' }
OPSimulationSessionTest >> testWithoutModelChangeReactionSuppressesSelfInitiatedEditsAndAbortVisualsOnLifecycle [

	| undoManager firstViewModel reloadedCount abortCount cancelCount watcher |
	undoManager := diagramController undoManager.
	firstViewModel := diagramController projectController viewModelRegistry viewModelFor: firstElement.
	reloadedCount := 0.
	abortCount := 0.
	cancelCount := 0.
	session := OPSimulationSession diagramController: diagramController simulatorClass: OPTestSimulationDiagramSimulator.
	session
		uiDispatcher: [ :aBlock | aBlock value ];
		onReloaded: [ reloadedCount := reloadedCount + 1 ];
		onAbortVisuals: [ abortCount := abortCount + 1 ];
		onCancelVisuals: [ cancelCount := cancelCount + 1 ];
		start.
	watcher := session diagramWatcher.

	session withoutModelChangeReactionDo: [
			undoManager execute: (OPPropertyChangeCommand
					 viewModel: firstViewModel
					 selector: #name
					 oldValue: 'First'
					 newValue: 'Self Saved').
			firstElement name: 'Self Direct' ].
	self assert: reloadedCount equals: 0.

	"Step and saveState use cancelVisuals; reset, reload, and close use abortVisuals"
	session step.
	self assert: cancelCount equals: 1.
	self assert: abortCount equals: 0.
	session saveState.
	self assert: cancelCount equals: 2.
	self assert: abortCount equals: 0.

	session reset.
	self assert: abortCount equals: 1.
	session reload.
	self assert: abortCount equals: 2.

	self
		assert: (undoManager announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == watcher ])
		description: 'Active session watcher must subscribe to undo manager announcer'.
	session close.
	self assert: abortCount equals: 3.
	self
		deny: (undoManager announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == watcher ])
		description: 'Closing session must unsubscribe its watcher from undo manager announcer'
]

{ #category : 'private' }
OPSimulationSessionTest >> waitForSemaphore: aSemaphore timeoutMilliseconds: aTimeoutMilliseconds [

	| startTime |
	Processor activeProcess == UIManager default uiProcess ifFalse: [
		^ aSemaphore waitTimeoutMilliseconds: aTimeoutMilliseconds ].
	startTime := Time millisecondClockValue.
	[ aSemaphore waitTimeoutMilliseconds: 10 ] whileTrue: [
			(Time millisecondsSince: startTime) >= aTimeoutMilliseconds ifTrue: [ ^ true ].
			self currentWorld doOneCycleNow ].
	^ false
]
