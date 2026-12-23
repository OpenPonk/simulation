"
Observes diagram-scoped model changes and editor closure for an open simulation tool window. Filters undo/redo notifications by affected root model, suppresses duplicate non-undo announcements while an undo transaction is busy, and cleans up all subscriptions on stop.
"
Class {
	#name : 'OPSimulationDiagramWatcher',
	#superclass : 'Object',
	#instVars : [
		'diagramController',
		'onModelChangedBlock',
		'onEditorClosedBlock',
		'suppressingModelChanges',
		'isWatching',
		'onElementRenderedBlock'
	],
	#category : 'OpenPonk-Simulation-Simulation',
	#package : 'OpenPonk-Simulation',
	#tag : 'Simulation'
}

{ #category : 'instance creation' }
OPSimulationDiagramWatcher class >> on: aDiagramController [

	^ self new
		  diagramController: aDiagramController;
		  yourself
]

{ #category : 'accessing' }
OPSimulationDiagramWatcher >> diagramController [

	^ diagramController
]

{ #category : 'accessing' }
OPSimulationDiagramWatcher >> diagramController: aDiagramController [

	diagramController == aDiagramController ifTrue: [ ^ self ].
	isWatching ifTrue: [ self stop ].
	diagramController := aDiagramController
]

{ #category : 'accessing' }
OPSimulationDiagramWatcher >> diagramModel [

	^ diagramController ifNotNil: [ :controller | controller model ]
]

{ #category : 'private' }
OPSimulationDiagramWatcher >> handleEditorClosed: anAnnouncement [

	isWatching ifFalse: [ ^ self ].
	anAnnouncement editor == diagramController editor ifTrue: [ onEditorClosedBlock ifNotNil: [ :callback | callback value ] ]
]

{ #category : 'private' }
OPSimulationDiagramWatcher >> handleElementRendered: anAnnouncement [

	isWatching ifFalse: [ ^ self ].
	onElementRenderedBlock ifNotNil: [ :callback | callback value: anAnnouncement controller ]
]

{ #category : 'private' }
OPSimulationDiagramWatcher >> handleModelAnnouncement: anAnnouncement [

	isWatching ifFalse: [ ^ self ].
	suppressingModelChanges ifTrue: [ ^ self ].
	(self undoManager isNotNil and: [ self undoManager isBusy ]) ifTrue: [ ^ self ].
	onModelChangedBlock ifNotNil: [ :callback | callback value ]
]

{ #category : 'private' }
OPSimulationDiagramWatcher >> handleUndoRedoChanged: anAnnouncement [

	| command |
	isWatching ifFalse: [ ^ self ].
	suppressingModelChanges ifTrue: [ ^ self ].
	command := anAnnouncement command.
	command ifNil: [ ^ self ].
	(command affectsRootModel: self diagramModel) ifFalse: [ ^ self ].
	onModelChangedBlock ifNotNil: [ :callback | callback value ]
]

{ #category : 'initialization' }
OPSimulationDiagramWatcher >> initialize [

	super initialize.
	suppressingModelChanges := false.
	isWatching := false
]

{ #category : 'testing' }
OPSimulationDiagramWatcher >> isWatching [

	^ isWatching
]

{ #category : 'callbacks' }
OPSimulationDiagramWatcher >> onEditorClosed: aBlock [

	onEditorClosedBlock := aBlock
]

{ #category : 'callbacks' }
OPSimulationDiagramWatcher >> onElementRendered: aBlock [

	onElementRenderedBlock := aBlock
]

{ #category : 'callbacks' }
OPSimulationDiagramWatcher >> onModelChanged: aBlock [

	onModelChangedBlock := aBlock
]

{ #category : 'actions' }
OPSimulationDiagramWatcher >> start [

	(isWatching or: [ diagramController isNil ]) ifTrue: [ ^ self ].
	isWatching := true.
	self undoManager ifNotNil: [ :activeUndoManager |
		activeUndoManager announcer weak when: OPUndoRedoChanged send: #handleUndoRedoChanged: to: self ].
	self diagramModel ifNotNil: [ :activeModel |
			activeModel
				weakWhen: OPModelChanged send: #handleModelAnnouncement: to: self;
				weakWhen: OPModelContentReplaced send: #handleModelAnnouncement: to: self ].
	diagramController announcer weak when: OPDiagramElementRendered send: #handleElementRendered: to: self.
	diagramController workbenchAnnouncer ifNotNil: [ :workbenchAnnouncer |
		workbenchAnnouncer weak when: OPEditorClosed send: #handleEditorClosed: to: self ]
]

{ #category : 'actions' }
OPSimulationDiagramWatcher >> stop [

	isWatching ifFalse: [ ^ self ].
	isWatching := false.
	self undoManager ifNotNil: [ :activeUndoManager | activeUndoManager announcer unsubscribe: self ].
	self diagramModel ifNotNil: [ :activeModel | activeModel announcer unsubscribe: self ].
	diagramController announcer unsubscribe: self.
	diagramController workbenchAnnouncer ifNotNil: [ :workbenchAnnouncer | workbenchAnnouncer unsubscribe: self ]
]

{ #category : 'accessing' }
OPSimulationDiagramWatcher >> undoManager [

	^ diagramController ifNotNil: [ :controller | controller projectController ifNotNil: [ controller undoManager ] ]
]

{ #category : 'actions' }
OPSimulationDiagramWatcher >> withoutModelChangeReactionDo: aBlock [

	| wasSuppressing |
	wasSuppressing := suppressingModelChanges.
	suppressingModelChanges := true.
	^ aBlock ensure: [ suppressingModelChanges := wasSuppressing ]
]
