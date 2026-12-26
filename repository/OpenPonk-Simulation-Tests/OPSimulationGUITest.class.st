"
Headless UI tests for OPSimulationGUI covering singleton-like controller lookup, button actions, layout construction, model change reload, window lifecycle, and idempotent cleanup.
"
Class {
	#name : 'OPSimulationGUITest',
	#superclass : 'OPAbstractUITest',
	#instVars : [
		'openWindowsBefore',
		'rootModel',
		'firstElement',
		'secondElement',
		'editor',
		'diagramController',
		'elementController',
		'simulationGui',
		'workbenchAnnouncer'
	],
	#category : 'OpenPonk-Simulation-Tests-Simulation',
	#package : 'OpenPonk-Simulation-Tests',
	#tag : 'Simulation'
}

{ #category : 'running' }
OPSimulationGUITest >> setUp [

	super setUp.
	openWindowsBefore := (self currentWorld submorphs select: [ :eachMorph | eachMorph isSystemWindow ]) asIdentitySet.
	OPPluginRegistry setDefault: (OPPluginRegistry new
			 add: OPTestPlugin new;
			 yourself).
	self setUpModel.
	self setUpDiagramController
]

{ #category : 'running' }
OPSimulationGUITest >> setUpDiagramController [

	| project diagram projectController plugin |
	project := OPProject named: 'Simulation GUI Test'.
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
OPSimulationGUITest >> setUpModel [

	rootModel := OPTestSimulationModel new
		             name: 'Test Model';
		             yourself.
	firstElement := OPTestSimulationModel new
		                name: 'First';
		                yourself.
	secondElement := OPTestSimulationModel new
		                 name: 'Second';
		                 yourself.
	rootModel
		add: firstElement;
		add: secondElement
]

{ #category : 'running' }
OPSimulationGUITest >> tearDown [

	simulationGui ifNotNil: [ :gui | gui hasWindow ifTrue: [ gui window close ] ].
	OPSimulationRegistry default closeAll.
	self currentWorld submorphs
		select: [ :eachMorph | eachMorph isSystemWindow and: [ (openWindowsBefore includes: eachMorph) not ] ]
		thenDo: [ :eachWindow | eachWindow delete ].
	OPPluginRegistry resetDefault.
	simulationGui := nil.
	elementController := nil.
	diagramController := nil.
	workbenchAnnouncer := nil.
	editor := nil.
	secondElement := nil.
	firstElement := nil.
	rootModel := nil.
	openWindowsBefore := nil.
	super tearDown
]

{ #category : 'tests' }
OPSimulationGUITest >> testAnimatorToggleResetAndClosedGuiStepSafety [

	| completed |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: simulationGui showsAnimationControl description: 'Simulation GUI must show animation toggle by default'.
	self assert: simulationGui animator class identicalTo: OPSimulationAnimator.
	self assert: simulationGui animator isEnabled description: 'Simulation GUI animator must start enabled'.

	simulationGui controlsPresenter isAnimationEnabled: false.
	self deny: simulationGui animator isEnabled description: 'Unchecking animation toggle must disable animator'.
	simulationGui controlsPresenter isAnimationEnabled: true.
	self assert: simulationGui animator isEnabled description: 'Checking animation toggle must re-enable animator'.

	simulationGui session stepCompletionWaiter value.
	simulationGui session reset.

	simulationGui close.
	completed := false.
	simulationGui animateStepEvent: (OPSimulatorStepped simulator: nil transfers: #(  )) onCompleted: [ completed := true ].
	self assert: completed description: 'Closed simulation GUI must still execute completion callback immediately'
]

{ #category : 'tests' }
OPSimulationGUITest >> testAutoReloadOnUnsteppedEditDoesNotActivateWindowWhileMenuAndStepDo [

	| activateCount |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	activateCount := 0.
	simulationGui stub activate will: [ activateCount := activateCount + 1 ].

	firstElement name: 'Edited Before Step'.
	self deny: simulationGui session isStale description: 'Unstepped edit must auto-reload without marking stale'.
	self assert: activateCount equals: 0.

	OPTestSimulationGUI diagramController: diagramController.
	self assert: activateCount equals: 1.

	OPTestSimulationGUI stepSimulatorOfController: elementController.
	self assert: activateCount equals: 2
]

{ #category : 'tests' }
OPSimulationGUITest >> testBecomingStaleClearsVisualsAndThemeChangeWhileStaleDoesNotRepaint [

	| entityModel entityController entityShape originalColor clearCountBefore updateCountAfterStale |
	entityModel := OPTestEntityModel new.
	entityModel instVarNamed: #uuid put: UUID new.
	entityController := diagramController showInDiagramModel: entityModel.
	entityShape := entityController roassalShape.
	originalColor := entityShape color.

	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	simulationGui diagramSimulator addAction: [ :item | item step ].
	simulationGui session step.
	simulationGui highlighter highlightFillOfController: entityController color: Color green.
	self assert: entityShape color equals: Color green.

	clearCountBefore := simulationGui visualClearCount.
	firstElement name: 'Edited After Step'.

	self assert: simulationGui session isStale description: 'Editing model after step must mark simulation stale'.
	self assert: simulationGui visualClearCount equals: clearCountBefore + 1.
	self assert: entityShape color equals: originalColor.

	updateCountAfterStale := simulationGui visualUpdateCount.
	simulationGui refreshTheme.
	self assert: simulationGui visualUpdateCount equals: updateCountAfterStale.
	self assert: entityShape color equals: originalColor.

	simulationGui reloadController.
	self assert: simulationGui visualUpdateCount equals: updateCountAfterStale + 1
]

{ #category : 'tests' }
OPSimulationGUITest >> testButtonIconsResolveWithoutDeprecatedIconNameWarnings [

	| app requestedIconNames deprecatedIconNames |
	requestedIconNames := OrderedCollection new.
	app := SpApplication new.
	(app stub iconNamed: Any) will: [ :iconName |
			requestedIconNames add: iconName.
			Smalltalk ui icons iconNamed: iconName ].
	editor application: app.

	simulationGui := OPTestSimulationGUI new
		                 supportsSavingStateFlag: true;
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	simulationGui controlsPresenter updateRunningState: true.
	simulationGui controlsPresenter updateRunningState: false.

	self denyEmpty: requestedIconNames.
	deprecatedIconNames := requestedIconNames reject: [ :eachName | (Smalltalk ui icons basicIconFormSetNamed: eachName) isNotNil ].
	self assertEmpty: deprecatedIconNames.
	simulationGui buttons do: [ :eachButton |
		self assert: (eachButton icon isKindOf: Form) description: 'Every simulation control button must resolve a valid Form icon' ]
]

{ #category : 'tests' }
OPSimulationGUITest >> testButtonItemsAndModularCompositionWithoutMandatoryButtons [

	| buttonsByLabel saveCountBefore loadCountBefore |
	simulationGui := OPTestSimulationGUI new
		                 supportsSavingStateFlag: true;
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	self assert: (simulationGui buttons collect: #label as: Array) equals: #( 'Play' 'Step' 'Reset' 'Save state' 'Configure' ).
	self assert: simulationGui controlsPresenter layout class identicalTo: SpBoxLayout.

	buttonsByLabel := (simulationGui buttons collect: [ :eachButton | eachButton label -> eachButton ]) asDictionary.
	saveCountBefore := simulationGui diagramSimulator saveStateCount.
	(buttonsByLabel at: 'Save state') performAction.
	self assert: simulationGui diagramSimulator saveStateCount equals: saveCountBefore + 1.

	loadCountBefore := simulationGui diagramSimulator loadStateCount.
	(buttonsByLabel at: 'Reset') performAction.
	self assert: simulationGui diagramSimulator loadStateCount equals: loadCountBefore + 1.

	simulationGui customButtonsBlock: [ :gui |
			{
				gui newStepButton.
				gui newResetButton } ].
	simulationGui addButtons.
	self assert: (simulationGui buttons collect: #label as: Array) equals: #( 'Step' 'Reset' )
]

{ #category : 'tests' }
OPSimulationGUITest >> testClearSimulationVisualsAndStateSavedHook [

	| initialUpdateCount |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	initialUpdateCount := simulationGui visualUpdateCount.
	self assert: simulationGui visualClearCount equals: 0.

	simulationGui session reset.
	self assert: simulationGui visualClearCount equals: 1.
	self assert: simulationGui visualUpdateCount equals: initialUpdateCount + 1.

	simulationGui reloadController.
	self assert: simulationGui visualClearCount equals: 2.
	self assert: simulationGui visualUpdateCount equals: initialUpdateCount + 2.

	simulationGui session saveState.
	self assert: simulationGui visualUpdateCount equals: initialUpdateCount + 3.

	simulationGui close.
	self assert: simulationGui visualClearCount equals: 3
]

{ #category : 'tests' }
OPSimulationGUITest >> testCloseClosedWindowMorphAndActivateAreSafeBeforeOpenAndIdempotent [

	| unopenedGui activeWatcher |
	unopenedGui := OPTestSimulationGUI new.
	self deny: unopenedGui isOpen description: 'Unopened simulation GUI must not report open'.
	self assert: unopenedGui windowMorph identicalTo: nil.
	unopenedGui activate.
	unopenedGui close.
	unopenedGui closed.

	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	activeWatcher := simulationGui session diagramWatcher.
	self
		assert:
		(rootModel announcer subscriptions subscriptions anySatisfy: [ :eachSubscription | eachSubscription subscriber == activeWatcher ])
		description: 'Open simulation GUI session watcher must subscribe to model change announcements'.
	simulationGui close.
	self
		deny:
		(rootModel announcer subscriptions subscriptions anySatisfy: [ :eachSubscription | eachSubscription subscriber == activeWatcher ])
		description: 'Closing simulation GUI must unsubscribe its session watcher from model announcer'.
	simulationGui closed.
	self assert: simulationGui diagramController identicalTo: nil
]

{ #category : 'tests' }
OPSimulationGUITest >> testConfigurationSidebarToggleReloadAndWindowSizing [

	| compactWidth expandedWidth initialConfig |
	simulationGui := OPTestSimulationGUI new
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	self deny: simulationGui isConfigurationVisible description: 'Configuration sidebar must start collapsed'.
	self assert: simulationGui layout class identicalTo: SpBoxLayout.
	compactWidth := simulationGui preferredExtent x.

	simulationGui toggleConfiguration.
	self assert: simulationGui isConfigurationVisible description: 'toggleConfiguration must expand sidebar'.
	self assert: simulationGui layout class identicalTo: SpPanedLayout.
	initialConfig := simulationGui configurationPresenter.
	self assert: initialConfig diagramSimulator identicalTo: simulationGui diagramSimulator.
	expandedWidth := simulationGui preferredExtent x.
	self assert: expandedWidth > compactWidth description: 'Expanding configuration sidebar must widen window'.

	rootModel add: (OPTestSimulationModel new
			 name: 'Third';
			 yourself).
	self assert: simulationGui isConfigurationVisible description: 'Open configuration sidebar must stay open across reload'.
	self deny: simulationGui configurationPresenter identicalTo: initialConfig.
	self assert: simulationGui configurationPresenter diagramSimulator identicalTo: simulationGui diagramSimulator.

	simulationGui hideConfiguration.
	self deny: simulationGui isConfigurationVisible description: 'hideConfiguration must collapse sidebar'.
	self assert: simulationGui layout class identicalTo: SpBoxLayout.
	self assert: simulationGui preferredExtent x equals: compactWidth
]

{ #category : 'tests' }
OPSimulationGUITest >> testDefaultHooksOnMinimalSubclassAndStepConfigureButtonActions [

	| minimalGui stepButton configureButton actionCount |
	minimalGui := OPMinimalTestSimulationGUI diagramController: diagramController.
	[
		self deny: minimalGui hasConfiguration description: 'Base OPSimulationGUI must default hasConfiguration to false'.
		self deny: minimalGui supportsSavingState description: 'Base OPSimulationGUI must default supportsSavingState to false'.
		self assert: minimalGui showsDelayControl description: 'Base OPSimulationGUI must default showsDelayControl to true'.
		self assert: minimalGui buildConfigurationPresenter identicalTo: nil.
		self assert: (minimalGui buttons collect: #label as: Array) equals: #( 'Play' 'Step' 'Reset' ).

		minimalGui showConfiguration.
		self deny: minimalGui isConfigurationVisible description: 'showConfiguration must be a no-op when hasConfiguration is false'.
		minimalGui hideConfiguration.

		actionCount := 0.
		minimalGui diagramSimulator addAction: [ :item |
				actionCount := actionCount + 1.
				item step ].
		(minimalGui diagramSimulator simulatorOf: firstElement) addAction: [ :item |  ].
		stepButton := minimalGui buttons detect: [ :each | each label = 'Step' ].
		stepButton performAction.
		self assert: actionCount equals: 2 ] ensure: [ minimalGui close ].

	simulationGui := OPTestSimulationGUI new
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	configureButton := simulationGui buttons detect: [ :each | each label = 'Configure' ].
	configureButton performAction.
	self assert: simulationGui isConfigurationVisible description: 'Clicking Configure button must open sidebar'.
	configureButton performAction.
	self deny: simulationGui isConfigurationVisible description: 'Clicking Configure button again must hide sidebar'.

	simulationGui diagramSimulator addAction: [ :item | item step ].
	(simulationGui diagramSimulator simulatorOf: firstElement) addAction: [ :item |  ].
	simulationGui session step.
	self assert: simulationGui actionEvents size equals: 1
]

{ #category : 'tests' }
OPSimulationGUITest >> testDelaySelectionPersistsAcrossReloadAndEditorClosedClosesGui [

	| thirdElement |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	simulationGui controlsPresenter selectDelay: 500.
	self assert: simulationGui diagramSimulator delay equals: 500.

	thirdElement := OPTestSimulationModel new
		                name: 'Third';
		                yourself.
	rootModel add: thirdElement.
	self assert: simulationGui diagramSimulator delay equals: 500.

	workbenchAnnouncer announce: (OPEditorClosed on: editor).
	self deny: simulationGui isOpen description: 'Closing owning editor must close simulation GUI'.
	self assert: simulationGui diagramController identicalTo: nil.
	self assertEmpty: OPSimulationRegistry default openGuis
]

{ #category : 'tests' }
OPSimulationGUITest >> testDiagramControllerReturnsExistingOpenInstanceAndCreatesNewAfterClose [

	| reusedGui reopenedGui |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: simulationGui diagramController identicalTo: diagramController.
	self assert: simulationGui diagramModel identicalTo: rootModel.
	self assert: simulationGui isOpen description: 'Simulation GUI must report open after creation'.
	self assert: simulationGui windowMorph isNotNil description: 'Open simulation GUI must expose its window morph'.

	reusedGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: reusedGui identicalTo: simulationGui.

	simulationGui open.
	self assert: simulationGui isOpen description: 'Calling open on an already open simulation GUI must keep it open'.

	simulationGui close.
	self deny: simulationGui isOpen description: 'Simulation GUI must report closed after closing its window'.
	self assert: simulationGui diagramController identicalTo: nil.
	self assert: simulationGui diagramSimulator identicalTo: nil.

	reopenedGui := OPTestSimulationGUI diagramController: diagramController.
	self deny: reopenedGui identicalTo: simulationGui.
	self assert: reopenedGui isOpen description: 'Closing previous GUI must allow opening a new instance for the same controller'.
	simulationGui := reopenedGui
]

{ #category : 'tests' }
OPSimulationGUITest >> testElementRenderedEventRoutesThroughSessionToGuiHook [

	| renderedControllers |
	simulationGui := OPTestSimulationGUI new.
	simulationGui diagramController: diagramController.
	renderedControllers := OrderedCollection new.
	[
		diagramController announcer announce: (OPDiagramElementRendered controller: elementController).
		self
			assert: simulationGui session isActive
			description: 'Default handleElementRendered: hook must keep simulation session active without error'.

		simulationGui session onElementRendered: [ :renderedController | renderedControllers add: renderedController ].
		diagramController announcer announce: (OPDiagramElementRendered controller: elementController).
		self assert: renderedControllers equals: (OrderedCollection with: elementController) ] ensure: [ simulationGui closed ]
]

{ #category : 'tests' }
OPSimulationGUITest >> testInitializeWindowHandlesNamedUnnamedAndUnattachedStates [

	| unattachedGui |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: simulationGui window title equals: 'Simulation of Test Model'.
	simulationGui close.

	rootModel name: nil.
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: simulationGui window title equals: 'Simulation of '.
	simulationGui close.

	unattachedGui := OPTestSimulationGUI new.
	unattachedGui open.
	self assert: unattachedGui isOpen description: 'Unattached simulation GUI must open without diagramController'.
	unattachedGui close.
	self deny: unattachedGui isOpen description: 'Unattached simulation GUI must close cleanly'
]

{ #category : 'tests' }
OPSimulationGUITest >> testPlayPauseButtonRoutesThroughTogglePlayPauseHook [

	| playPauseButton toggleCount |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	playPauseButton := simulationGui buttons detect: [ :eachButton | eachButton label = 'Play' ].
	toggleCount := 0.
	simulationGui stub togglePlayPause will: [ toggleCount := toggleCount + 1 ].

	playPauseButton performAction.
	self assert: toggleCount equals: 1
]

{ #category : 'tests' }
OPSimulationGUITest >> testPlayPauseToggleAndStepDisableOnRunningStateChange [

	| playPauseButton stepButton |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	simulationGui session uiDispatcher: [ :aBlock | aBlock value ].
	playPauseButton := simulationGui buttons detect: [ :each | each label = 'Play' ].
	stepButton := simulationGui buttons detect: [ :each | each label = 'Step' ].
	self assert: stepButton isEnabled description: 'Step button must start enabled'.

	simulationGui diagramSimulator
		delay: 5000;
		addAction: [ :item | item step ].
	playPauseButton performAction.
	self assert: simulationGui session isRunning description: 'Clicking Play must start running simulation'.
	self assert: playPauseButton label equals: 'Pause'.
	self deny: stepButton isEnabled description: 'Step button must disable while simulation is running'.

	playPauseButton performAction.
	self deny: simulationGui session isRunning description: 'Clicking Pause must stop simulation'.
	self assert: playPauseButton label equals: 'Play'.
	self assert: stepButton isEnabled description: 'Step button must re-enable after pausing'
]

{ #category : 'tests' }
OPSimulationGUITest >> testReloadAndStaleAbortActiveAnimationWithoutRunningStaleCompletion [

	| completionCalled |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	simulationGui animator liveAnimationChecker: [ :canvas | canvas isNotNil ].

	completionCalled := false.
	simulationGui animator instVarNamed: #pendingCompletionBlock put: [ completionCalled := true ].
	simulationGui session reload.
	self deny: completionCalled description: 'Reload must cancel active animation without executing stale completion block'.

	simulationGui diagramSimulator addAction: [ :item | item step ].
	simulationGui session step.
	completionCalled := false.
	simulationGui animator instVarNamed: #pendingCompletionBlock put: [ completionCalled := true ].
	firstElement name: 'Triggers Stale'.
	self assert: simulationGui session isStale description: 'Edit after step must mark session stale'.
	self deny: completionCalled description: 'Becoming stale must cancel active animation without executing stale completion block'
]

{ #category : 'tests' }
OPSimulationGUITest >> testReloadControllerReactsToMultipleModelChildrenChangedEvents [

	| thirdElement initialSimulator simulatorAfterAdd simulatorAfterRemove |
	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	initialSimulator := simulationGui diagramSimulator.
	self assert: initialSimulator elements size equals: 2.

	thirdElement := OPTestSimulationModel new
		                name: 'Third';
		                yourself.
	rootModel add: thirdElement.
	simulatorAfterAdd := simulationGui diagramSimulator.
	self deny: simulatorAfterAdd identicalTo: initialSimulator.
	self assert: simulatorAfterAdd elements size equals: 3.

	rootModel remove: thirdElement.
	simulatorAfterRemove := simulationGui diagramSimulator.
	self deny: simulatorAfterRemove identicalTo: simulatorAfterAdd.
	self assert: simulatorAfterRemove elements size equals: 2.

	simulationGui close.
	simulationGui reloadController.
	self assert: simulationGui diagramController identicalTo: nil
]

{ #category : 'tests' }
OPSimulationGUITest >> testShowConfigurationIdempotencyNilPresenterAndReloadCollapse [

	| initialConfig |
	simulationGui := OPTestSimulationGUI new
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	simulationGui stub buildConfigurationPresenter willReturn: nil.
	simulationGui showConfiguration.
	self deny: simulationGui isConfigurationVisible description: 'showConfiguration must stay collapsed when presenter is nil'.
	self assert: simulationGui layout class identicalTo: SpBoxLayout.
	simulationGui close.

	simulationGui := OPTestSimulationGUI new
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	simulationGui showConfiguration.
	initialConfig := simulationGui configurationPresenter.
	simulationGui showConfiguration.
	self assert: simulationGui configurationPresenter identicalTo: initialConfig.
	self assert: simulationGui isConfigurationVisible description: 'Repeated showConfiguration must remain visible'.

	simulationGui hasConfigurationFlag: false.
	rootModel add: (OPTestSimulationModel new
			 name: 'Third';
			 yourself).
	self deny: simulationGui isConfigurationVisible description: 'Reload returning nil configuration presenter must collapse sidebar'.
	self assert: simulationGui configurationPresenter identicalTo: nil.
	self assert: simulationGui layout class identicalTo: SpBoxLayout
]

{ #category : 'tests' }
OPSimulationGUITest >> testSimulationStateAndAnimationLayersComposeAboveValidationAndPreserveUnderlyingHighlights [

	| entityModel entityShape validationHighlighter |
	entityModel := OPTestEntityModel new.
	entityModel instVarNamed: #uuid put: UUID new.
	entityShape := (diagramController showInDiagramModel: entityModel) roassalShape.
	entityShape borderColor: Color black.
	entityShape borderWidth: 1.

	validationHighlighter := OPDiagramHighlighter
		                         on: diagramController
		                         layer: #validationSeverity
		                         priority: OPDiagramHighlighter validationSeverityPriority.
	validationHighlighter highlightStrokeOfModel: entityModel color: Color red.
	self assert: entityShape borderColor equals: Color red.

	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	self assert: simulationGui highlighter priority equals: OPDiagramHighlighter simulationStatePriority.
	self assert: simulationGui animator highlighter priority equals: OPDiagramHighlighter simulationAnimationPriority.
	self deny: simulationGui animator highlighter identicalTo: simulationGui highlighter.

	simulationGui highlighter highlightStrokeOfModel: entityModel color: Color green width: 2.
	self assert: entityShape borderColor equals: Color green.
	self assert: entityShape border width equals: 2.

	simulationGui animator highlighter highlightStrokeOfModel: entityModel color: Color orange width: 3.
	self assert: entityShape borderColor equals: Color orange.
	self assert: entityShape border width equals: 3.

	simulationGui animator highlighter restoreStrokeOfModel: entityModel.
	self assert: entityShape borderColor equals: Color green.
	self assert: entityShape border width equals: 2.

	simulationGui close.
	self assert: entityShape borderColor equals: Color red.
	self assert: entityShape border width equals: 1.

	validationHighlighter clearAll.
	self assert: entityShape borderColor equals: Color black.
	self assert: entityShape border width equals: 1
]

{ #category : 'tests' }
OPSimulationGUITest >> testStaleBannerDisablesPlaybackAndSaveStateAndRecoversOnReloadOrReset [

	| buttonsByLabel playButton stepButton saveStateButton resetButton compactHeight staleHeight stepBefore |
	simulationGui := OPTestSimulationGUI new
		                 supportsSavingStateFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	self deny: simulationGui controlsPresenter isStale description: 'Controls presenter must start non-stale'.
	compactHeight := simulationGui preferredExtent y.

	"Renaming root model while unstepped auto-reloads and updates window title"
	rootModel name: 'Renamed Model'.
	self assert: simulationGui window title equals: 'Simulation of Renamed Model'.
	self
		deny: simulationGui controlsPresenter isStale
		description: 'Unstepped root rename must auto-reload without showing stale banner'.

	buttonsByLabel := (simulationGui buttons collect: [ :eachButton | eachButton label -> eachButton ]) asDictionary.
	playButton := buttonsByLabel at: 'Play'.
	stepButton := buttonsByLabel at: 'Step'.
	saveStateButton := buttonsByLabel at: 'Save state'.
	resetButton := buttonsByLabel at: 'Reset'.

	"Step once, then edit model -> stale banner appears and disables Play, Step, and Save state"
	simulationGui diagramSimulator addAction: [ :item | item step ].
	stepButton performAction.
	stepBefore := (simulationGui diagramSimulator simulatorOf: firstElement) stepCount.
	firstElement name: 'Edited After Step'.

	self assert: simulationGui session isStale description: 'Stepped edit must mark session stale'.
	self assert: simulationGui controlsPresenter isStale description: 'Controls presenter must reflect stale state'.
	self assert: simulationGui controlsPresenter staleLabel label equals: 'Model changed — reload to continue'.
	self assert: simulationGui controlsPresenter reloadButton label equals: 'Reload'.
	staleHeight := simulationGui preferredExtent y.
	self assert: staleHeight > compactHeight description: 'Showing stale banner must grow preferred window height'.
	self deny: playButton isEnabled description: 'Play button must be disabled while stale'.
	self deny: stepButton isEnabled description: 'Step button must be disabled while stale'.
	self deny: saveStateButton isEnabled description: 'Save state button must be disabled while stale'.
	self assert: resetButton isEnabled description: 'Reset button must remain enabled while stale'.

	"Element play-click stepping is ignored while stale"
	simulationGui stepSimulatorOfController: elementController.
	self assert: (simulationGui diagramSimulator simulatorOf: firstElement) stepCount equals: stepBefore.

	"Reload button recovers from stale state"
	simulationGui controlsPresenter reloadButton performAction.
	self deny: simulationGui session isStale description: 'Clicking Reload must clear stale session state'.
	self deny: simulationGui controlsPresenter isStale description: 'Clicking Reload must hide stale banner'.
	self assert: playButton isEnabled description: 'Play button must re-enable after reload'.
	self assert: stepButton isEnabled description: 'Step button must re-enable after reload'.
	self assert: saveStateButton isEnabled description: 'Save state button must re-enable after reload'.
	self assert: simulationGui preferredExtent y equals: compactHeight.

	"Reset button also recovers from stale state"
	simulationGui diagramSimulator addAction: [ :item | item step ].
	stepButton performAction.
	firstElement name: 'Edited Again'.
	self assert: simulationGui controlsPresenter isStale description: 'Second stepped edit must show stale banner again'.
	resetButton performAction.
	self deny: simulationGui session isStale description: 'Clicking Reset while stale must reload and clear stale state'.
	self deny: simulationGui controlsPresenter isStale description: 'Clicking Reset while stale must hide stale banner'
]

{ #category : 'tests' }
OPSimulationGUITest >> testStepSimulatorOfControllerStepsElementAndReturnsGui [

	| returnedGui firstSimulator secondSimulator |
	returnedGui := OPTestSimulationGUI stepSimulatorOfController: elementController.
	simulationGui := returnedGui.
	self assert: returnedGui class identicalTo: OPTestSimulationGUI.
	self assert: returnedGui diagramController identicalTo: diagramController.

	firstSimulator := returnedGui diagramSimulator simulatorOf: firstElement.
	secondSimulator := returnedGui diagramSimulator simulatorOf: secondElement.
	self assert: firstSimulator stepCount equals: 1.
	self assert: secondSimulator stepCount equals: 0.

	returnedGui stepSimulatorOfController: elementController.
	self assert: firstSimulator stepCount equals: 2
]

{ #category : 'tests' }
OPSimulationGUITest >> testThemeChangeRefreshesControlIconsVisualsAndUnsubscribesOnClose [

	| app stepForm1 stepForm2 stepButton layoutBefore visualCountBefore windowGui window |
	stepForm1 := Form extent: 16 @ 16 depth: 32.
	stepForm2 := Form extent: 16 @ 16 depth: 32.
	app := SpApplication new.
	(app stub iconNamed: Any) will: [ :iconName |
			iconName == #forward
				ifTrue: [ stepForm1 ]
				ifFalse: [ Smalltalk ui icons iconNamed: iconName ] ].
	editor application: app.

	simulationGui := OPTestSimulationGUI new
		                 supportsSavingStateFlag: true;
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	self
		assert: (OPDiagramTheme announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == simulationGui ])
		description: 'Opening simulation GUI must subscribe to OPThemeChanged announcements'.

	stepButton := simulationGui buttons detect: [ :each | each label = 'Step' ].
	self assert: stepButton icon identicalTo: stepForm1.
	layoutBefore := simulationGui controlsPresenter layout.
	visualCountBefore := simulationGui visualUpdateCount.

	stepForm1 := stepForm2.
	OPDiagramTheme announceThemeChanged.
	self assert: stepButton icon identicalTo: stepForm2.
	self assert: simulationGui controlsPresenter layout identicalTo: layoutBefore.
	self assert: simulationGui visualUpdateCount equals: visualCountBefore + 1.

	simulationGui close.
	self
		deny: (OPDiagramTheme announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == simulationGui ])
		description: 'Closing simulation GUI must unsubscribe from OPThemeChanged announcements'.

	windowGui := OPTestSimulationGUI new.
	window := windowGui asWindow.
	[
		window open.
		self
			assert: (OPDiagramTheme announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == windowGui ])
			description: 'Opening simulation GUI via asWindow must subscribe to OPThemeChanged announcements'.
		windowGui refreshTheme ] ensure: [ window close ].
	self
		deny: (OPDiagramTheme announcer subscriptions subscriptions anySatisfy: [ :each | each subscriber == windowGui ])
		description: 'Closing simulation GUI window created via asWindow must unsubscribe from OPThemeChanged announcements'
]

{ #category : 'tests' }
OPSimulationGUITest >> testThemeSubscriptionOnUnopenedWindowIsWeak [

	| unopenedGui unopenedWindow subscriptions subscription |
	unopenedGui := OPTestSimulationGUI new.
	[
		unopenedWindow := unopenedGui asWindow.
		self assert: unopenedWindow presenter identicalTo: unopenedGui.
		subscriptions := OPDiagramTheme announcer subscriptions subscriptions select: [ :each | each subscriber == unopenedGui ].
		self assert: subscriptions size equals: 1.
		subscription := subscriptions anyOne.
		self assert: subscription class identicalTo: WeakAnnouncementSubscription.
		self assert: subscription announcementClass identicalTo: OPThemeChanged.
		self assert: subscription subscriber identicalTo: unopenedGui.
		self assert: subscription action class identicalTo: WeakMessageSend.
		self assert: subscription action receiver identicalTo: unopenedGui.
		self assert: subscription action selector equals: #refreshTheme ] ensure: [ OPDiagramTheme announcer unsubscribe: unopenedGui ]
]

{ #category : 'tests' }
OPSimulationGUITest >> testUnopenedGuiSessionCloseCleansUpAndResetRefreshesOpenConfiguration [

	| unopenedGui configBefore refreshCountBefore |
	unopenedGui := OPTestSimulationGUI new
		               diagramController: diagramController;
		               yourself.
	self deny: unopenedGui isOpen description: 'GUI initialized without #open must report not open'.
	unopenedGui session close.
	self assert: unopenedGui diagramController identicalTo: nil.
	self assert: unopenedGui session identicalTo: nil.

	simulationGui := OPTestSimulationGUI new
		                 hasConfigurationFlag: true;
		                 diagramController: diagramController;
		                 open;
		                 yourself.
	simulationGui showConfiguration.
	configBefore := simulationGui configurationPresenter.
	refreshCountBefore := configBefore refreshCount.
	simulationGui session reset.
	self assert: configBefore refreshCount equals: refreshCountBefore + 1
]

{ #category : 'tests' }
OPSimulationGUITest >> testUpdateWindowTitleHandlesUnattachedGuiAndNilModelName [

	| unattachedGui |
	unattachedGui := OPTestSimulationGUI new.
	unattachedGui updateWindowTitle.
	self assert: unattachedGui diagramController identicalTo: nil.

	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	rootModel name: nil.
	self assert: simulationGui window title equals: 'Simulation of '
]

{ #category : 'tests' }
OPSimulationGUITest >> testVisualHooksAndAutomaticHighlightCleanupOnResetReloadAndClose [

	| entityModel entityController entityShape originalColor visualCountAfterLoad |
	entityModel := OPTestEntityModel new.
	entityModel instVarNamed: #uuid put: UUID new.
	entityController := diagramController showInDiagramModel: entityModel.
	entityShape := entityController roassalShape.
	originalColor := entityShape color.

	simulationGui := OPTestSimulationGUI diagramController: diagramController.
	visualCountAfterLoad := simulationGui visualUpdateCount.
	self assert: visualCountAfterLoad equals: 1.

	simulationGui highlighter highlightFillOfController: entityController color: Color green.
	self assert: entityShape color equals: Color green.
	simulationGui session reset.
	self assert: entityShape color equals: originalColor.
	self assert: simulationGui visualUpdateCount equals: visualCountAfterLoad + 1.

	simulationGui highlighter highlightFillOfController: entityController color: Color yellow.
	self assert: entityShape color equals: Color yellow.
	simulationGui reloadController.
	self assert: entityShape color equals: originalColor.
	self assert: simulationGui visualUpdateCount equals: visualCountAfterLoad + 2.

	simulationGui highlighter highlightFillOfController: entityController color: Color orange.
	self assert: entityShape color equals: Color orange.
	simulationGui close.
	self assert: entityShape color equals: originalColor
]
