"
Headless coordinator managing the lifecycle between a diagram controller and its diagram simulator. Handles simulator creation, model-change reloads, editor-close cleanup, preserved step delay, playback actions, and thread-safe UI dispatch independently of Spec2 widgets.
"
Class {
	#name : 'OPSimulationSession',
	#superclass : 'Object',
	#instVars : [
		'diagramController',
		'simulatorClass',
		'diagramSimulator',
		'delayInMilliseconds',
		'uiDispatcher',
		'pendingStepSemaphores',
		'callbacks',
		'isActive',
		'stepCompletionWaiter',
		'hasStepped',
		'isStale',
		'suppressingModelChanges'
	],
	#category : 'OpenPonk-Simulation-Simulation',
	#package : 'OpenPonk-Simulation',
	#tag : 'Simulation'
}

{ #category : 'instance creation' }
OPSimulationSession class >> diagramController: aDiagramController simulatorClass: aSimulatorClass [

	^ self new
		  diagramController: aDiagramController;
		  simulatorClass: aSimulatorClass;
		  yourself
]

{ #category : 'private' }
OPSimulationSession >> abortVisuals [

	callbacks at: #abortVisuals ifPresent: [ :aBlock |
			aBlock value.
			^ self ].
	self invokeCallback: #cancelVisuals
]

{ #category : 'private' }
OPSimulationSession >> cancelPendingStepWaits [

	pendingStepSemaphores copy do: [ :eachSemaphore |
			pendingStepSemaphores remove: eachSemaphore ifAbsent: [ ].
			eachSemaphore signal ]
]

{ #category : 'actions' }
OPSimulationSession >> close [

	isActive ifFalse: [ ^ self ].
	isActive := false.
	self stopSimulator.
	self cancelPendingStepWaits.
	self abortVisuals.
	self unsubscribeFromDiagram.
	self tearDownSimulator.
	hasStepped := false.
	isStale := false.
	self invokeCallback: #closed
]

{ #category : 'private' }
OPSimulationSession >> defaultUiDispatcher [

	^ [ :aBlock |
		  | uiProcess |
		  uiProcess := UIManager default uiProcess.
		  (uiProcess isNil or: [ uiProcess == Processor activeProcess or: [ uiProcess isTerminated ] ])
			  ifTrue: [ aBlock value ]
			  ifFalse: [ self executeOnUiThreadAndWait: aBlock ] ]
]

{ #category : 'accessing' }
OPSimulationSession >> delay [

	^ delayInMilliseconds
]

{ #category : 'accessing' }
OPSimulationSession >> delay: anInteger [

	delayInMilliseconds := anInteger.
	diagramSimulator ifNotNil: [ :simulator | simulator delay: anInteger ]
]

{ #category : 'accessing' }
OPSimulationSession >> diagramController [

	^ diagramController
]

{ #category : 'accessing' }
OPSimulationSession >> diagramController: aDiagramController [

	diagramController := aDiagramController
]

{ #category : 'accessing' }
OPSimulationSession >> diagramModel [

	^ diagramController ifNotNil: [ :controller | controller model ]
]

{ #category : 'accessing' }
OPSimulationSession >> diagramSimulator [

	^ diagramSimulator
]

{ #category : 'private' }
OPSimulationSession >> dispatchToUI: aBlock [

	^ self uiDispatcher value: aBlock
]

{ #category : 'private' }
OPSimulationSession >> executeOnUiThreadAndWait: aBlock [

	| completionSemaphore |
	completionSemaphore := Semaphore new.
	pendingStepSemaphores add: completionSemaphore.
	[
		UIManager default defer: [
				[ aBlock value ] ensure: [
						pendingStepSemaphores remove: completionSemaphore ifAbsent: [ ].
						completionSemaphore signal ] ].
		completionSemaphore wait ] ensure: [ pendingStepSemaphores remove: completionSemaphore ifAbsent: [ ] ]
]

{ #category : 'private' }
OPSimulationSession >> finishSaveState [

	diagramSimulator saveState.
	hasStepped := false.
	self invokeCallback: #stateSaved
]

{ #category : 'private' }
OPSimulationSession >> handleEditorClosed: anAnnouncement [

	diagramController ifNil: [ ^ self ].
	anAnnouncement editor == diagramController editor ifTrue: [ self close ]
]

{ #category : 'private' }
OPSimulationSession >> handleExternalModelChange [

	hasStepped ifFalse: [ ^ self reload ].
	self markStale
]

{ #category : 'private' }
OPSimulationSession >> handleModelAnnouncement: anAnnouncement [

	isActive ifFalse: [ ^ self ].
	suppressingModelChanges ifTrue: [ ^ self ].
	(self undoManager isNotNil and: [ self undoManager isBusy ]) ifTrue: [ ^ self ].
	self handleExternalModelChange
]

{ #category : 'private' }
OPSimulationSession >> handleUndoRedoChanged: anAnnouncement [

	| command |
	isActive ifFalse: [ ^ self ].
	suppressingModelChanges ifTrue: [ ^ self ].
	command := anAnnouncement command.
	command ifNil: [ ^ self ].
	(command affectsRootModel: self diagramModel) ifFalse: [ ^ self ].
	self handleExternalModelChange
]

{ #category : 'testing' }
OPSimulationSession >> hasStepped [

	^ hasStepped
]

{ #category : 'initialization' }
OPSimulationSession >> initialize [

	super initialize.
	delayInMilliseconds := 1000.
	uiDispatcher := self defaultUiDispatcher.
	stepCompletionWaiter := [ ].
	pendingStepSemaphores := IdentitySet new.
	callbacks := IdentityDictionary new.
	isActive := false.
	hasStepped := false.
	isStale := false.
	suppressingModelChanges := false
]

{ #category : 'private' }
OPSimulationSession >> invokeCallback: aKey [

	callbacks at: aKey ifPresent: [ :aBlock | aBlock value ]
]

{ #category : 'private' }
OPSimulationSession >> invokeCallback: aKey with: anArgument [

	callbacks at: aKey ifPresent: [ :aBlock | aBlock cull: anArgument ]
]

{ #category : 'testing' }
OPSimulationSession >> isActive [

	^ isActive
]

{ #category : 'testing' }
OPSimulationSession >> isRunning [

	^ diagramSimulator isNotNil and: [ diagramSimulator isRunning ]
]

{ #category : 'testing' }
OPSimulationSession >> isStale [

	^ isStale
]

{ #category : 'private' }
OPSimulationSession >> loadSimulator [

	diagramSimulator := simulatorClass model: self diagramModel.
	diagramSimulator
		delay: delayInMilliseconds;
		stepRunner: [ :aBlock | self dispatchToUI: aBlock ];
		stepCycleWaiter: [ :elapsedMs :delayMs :waitSemaphore |
			self waitForStepCycleAfter: elapsedMs delay: delayMs waitSemaphore: waitSemaphore ].
	self subscribeToSimulator
]

{ #category : 'private' }
OPSimulationSession >> markStale [

	self stopSimulator.
	self cancelPendingStepWaits.
	self abortVisuals.
	self updateStaleState: true
]

{ #category : 'callbacks' }
OPSimulationSession >> onAbortVisuals: aBlock [

	callbacks at: #abortVisuals put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onAction: aBlock [

	callbacks at: #action put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onCancelVisuals: aBlock [

	callbacks at: #cancelVisuals put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onClosed: aBlock [

	callbacks at: #closed put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onReloaded: aBlock [

	callbacks at: #reloaded put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onReset: aBlock [

	callbacks at: #reset put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onRunningStateChanged: aBlock [

	callbacks at: #runningStateChanged put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onStaleStateChanged: aBlock [

	callbacks at: #staleStateChanged put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onStateSaved: aBlock [

	callbacks at: #stateSaved put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onStepped: aBlock [

	callbacks at: #stepped put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onWillReload: aBlock [

	callbacks at: #willReload put: aBlock
]

{ #category : 'callbacks' }
OPSimulationSession >> onWillStep: aBlock [

	callbacks at: #willStep put: aBlock
]

{ #category : 'actions' }
OPSimulationSession >> pause [

	self stopSimulator.
	self cancelPendingStepWaits.
	self invokeCallback: #cancelVisuals
]

{ #category : 'actions' }
OPSimulationSession >> play [

	isStale ifTrue: [ ^ self ].
	diagramSimulator ifNotNil: [ :simulator | simulator repeat ]
]

{ #category : 'actions' }
OPSimulationSession >> reload [

	isActive ifFalse: [ ^ self ].
	self stopSimulator.
	self cancelPendingStepWaits.
	self abortVisuals.
	self invokeCallback: #willReload.
	self tearDownSimulator.
	hasStepped := false.
	self updateStaleState: false.
	self loadSimulator.
	self invokeCallback: #reloaded
]

{ #category : 'actions' }
OPSimulationSession >> reset [

	isStale ifTrue: [ ^ self reload ].
	self stopSimulator.
	self cancelPendingStepWaits.
	self abortVisuals.
	hasStepped := false.
	diagramSimulator ifNotNil: [ :simulator | simulator reset ]
]

{ #category : 'actions' }
OPSimulationSession >> saveState [

	isStale ifTrue: [ ^ self ].
	self invokeCallback: #cancelVisuals.
	diagramSimulator ifNil: [ ^ self ].
	self finishSaveState
]

{ #category : 'accessing' }
OPSimulationSession >> simulatorClass [

	^ simulatorClass
]

{ #category : 'accessing' }
OPSimulationSession >> simulatorClass: aSimulatorClass [

	simulatorClass := aSimulatorClass
]

{ #category : 'actions' }
OPSimulationSession >> start [

	isActive ifTrue: [ ^ self ].
	isActive := true.
	self
		loadSimulator;
		subscribeToDiagram
]

{ #category : 'actions' }
OPSimulationSession >> step [

	isStale ifTrue: [ ^ self ].
	self invokeCallback: #cancelVisuals.
	diagramSimulator ifNotNil: [ :simulator | simulator step ]
]

{ #category : 'accessing' }
OPSimulationSession >> stepCompletionWaiter [

	^ stepCompletionWaiter
]

{ #category : 'accessing' }
OPSimulationSession >> stepCompletionWaiter: aBlock [

	stepCompletionWaiter := aBlock
]

{ #category : 'actions' }
OPSimulationSession >> stepElementController: anElementController [

	| elementSimulator |
	(isStale or: [ diagramSimulator isNil ]) ifTrue: [ ^ self ].
	self invokeCallback: #cancelVisuals.
	elementSimulator := diagramSimulator simulatorOf: anElementController model.
	diagramSimulator stepElement: elementSimulator
]

{ #category : 'private' }
OPSimulationSession >> stopSimulator [

	diagramSimulator ifNotNil: [ :simulator | simulator stop ]
]

{ #category : 'private' }
OPSimulationSession >> subscribeToDiagram [

	self undoManager ifNotNil: [ :activeUndoManager |
		activeUndoManager announcer weak when: OPUndoRedoChanged send: #handleUndoRedoChanged: to: self ].
	self diagramModel ifNotNil: [ :diagramModel |
			diagramModel
				weakWhen: OPModelChanged send: #handleModelAnnouncement: to: self;
				weakWhen: OPModelContentReplaced send: #handleModelAnnouncement: to: self ].
	diagramController workbenchAnnouncer ifNotNil: [ :workbenchAnnouncer |
		workbenchAnnouncer weak when: OPEditorClosed send: #handleEditorClosed: to: self ]
]

{ #category : 'private' }
OPSimulationSession >> subscribeToSimulator [

	diagramSimulator
		when: OPSimulatorWillRun do: [ self invokeCallback: #runningStateChanged with: true ] for: self;
		when: OPSimulatorStoppedRun do: [ self invokeCallback: #runningStateChanged with: false ] for: self;
		when: OPSimulatorWillStep do: [ :event | self invokeCallback: #willStep with: event ] for: self;
		when: OPSimulatorStepped do: [ :event |
				hasStepped := true.
				self invokeCallback: #stepped with: event ]
		for: self;
		when: OPSimulatorReset do: [ :event | self invokeCallback: #reset with: event ] for: self.
	diagramSimulator simulableElementsDo: [ :eachElement |
		eachElement when: OPSimulatorDidAction do: [ :event | self invokeCallback: #action with: event ] for: self ]
]

{ #category : 'private' }
OPSimulationSession >> tearDownSimulator [

	| activeSimulator |
	self cancelPendingStepWaits.
	activeSimulator := diagramSimulator.
	diagramSimulator := nil.
	activeSimulator ifNil: [ ^ self ].
	activeSimulator
		unsubscribeAll: self;
		loadState
]

{ #category : 'actions' }
OPSimulationSession >> togglePlayPause [

	self isRunning
		ifTrue: [ self pause ]
		ifFalse: [ self play ]
]

{ #category : 'accessing' }
OPSimulationSession >> uiDispatcher [

	^ uiDispatcher
]

{ #category : 'accessing' }
OPSimulationSession >> uiDispatcher: aBlock [

	uiDispatcher := aBlock
]

{ #category : 'accessing' }
OPSimulationSession >> undoManager [

	^ diagramController ifNotNil: [ :controller | controller projectController ifNotNil: [ controller undoManager ] ]
]

{ #category : 'private' }
OPSimulationSession >> unsubscribeFromDiagram [

	diagramController ifNil: [ ^ self ].
	self undoManager ifNotNil: [ :activeUndoManager | activeUndoManager announcer unsubscribe: self ].
	self diagramModel ifNotNil: [ :diagramModel | diagramModel announcer unsubscribe: self ].
	diagramController workbenchAnnouncer ifNotNil: [ :workbenchAnnouncer | workbenchAnnouncer unsubscribe: self ]
]

{ #category : 'private' }
OPSimulationSession >> updateStaleState: aBoolean [

	isStale = aBoolean ifTrue: [ ^ self ].
	isStale := aBoolean.
	self invokeCallback: #staleStateChanged with: aBoolean
]

{ #category : 'private' }
OPSimulationSession >> waitForStepCycleAfter: elapsedMs delay: delayMs waitSemaphore: aWaitSemaphore [

	| waitStartMs visualWaitMs totalElapsedMs remainingMs |
	waitStartMs := Time millisecondClockValue.
	self stepCompletionWaiter value.
	self isRunning ifFalse: [ ^ self ].
	visualWaitMs := Time millisecondsSince: waitStartMs.
	totalElapsedMs := elapsedMs + visualWaitMs.
	remainingMs := delayMs - totalElapsedMs.
	remainingMs > 0
		ifTrue: [ aWaitSemaphore waitTimeoutMilliseconds: remainingMs ]
		ifFalse: [ visualWaitMs > 0 ifTrue: [ aWaitSemaphore waitTimeoutMilliseconds: 50 ] ]
]

{ #category : 'actions' }
OPSimulationSession >> withoutModelChangeReactionDo: aBlock [

	| wasSuppressing |
	wasSuppressing := suppressingModelChanges.
	suppressingModelChanges := true.
	^ aBlock ensure: [ suppressingModelChanges := wasSuppressing ]
]
