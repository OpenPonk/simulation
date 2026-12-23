"
Coordinates non-blocking repeated step execution on a background process with instant semaphore wake-up, generation guarding, configurable step delay, and injectable step execution dispatch.
"
Class {
	#name : 'OPSimulationPlaybackRunner',
	#superclass : 'Object',
	#instVars : [
		'delayInMilliseconds',
		'shouldRun',
		'runProcess',
		'waitSemaphore',
		'runGeneration',
		'stepRunner',
		'stepCycleWaiter',
		'canContinueBlock',
		'stepBlock',
		'onStartedBlock',
		'onStoppedBlock',
		'pendingStepSemaphores'
	],
	#category : 'OpenPonk-ModelSimulation-Simulators',
	#package : 'OpenPonk-ModelSimulation',
	#tag : 'Simulators'
}

{ #category : 'callbacks' }
OPSimulationPlaybackRunner >> canContinue: aZeroArgBlock [

	canContinueBlock := aZeroArgBlock
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> cancelPendingStepWaits [

	pendingStepSemaphores copy do: [ :eachSemaphore |
			pendingStepSemaphores remove: eachSemaphore ifAbsent: [ ].
			eachSemaphore signal ]
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> delay [

	^ delayInMilliseconds
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> delay: anIntegerMilliseconds [

	delayInMilliseconds := anIntegerMilliseconds
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> dispatchAndWait: aBlock using: aDispatcherBlock [

	| completionSemaphore |
	completionSemaphore := Semaphore new.
	pendingStepSemaphores add: completionSemaphore.
	[
		aDispatcherBlock value: [
				[ aBlock value ] ensure: [
						pendingStepSemaphores remove: completionSemaphore ifAbsent: [ ].
						completionSemaphore signal ] ].
		completionSemaphore wait ] ensure: [ pendingStepSemaphores remove: completionSemaphore ifAbsent: [ ] ]
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> executeViaStepRunner: aBlock [

	^ stepRunner value: aBlock
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> finishRunGeneration: aGeneration delayBlock: aDelayBlock maxSteps: aMaxStepsOrNil [

	runGeneration = aGeneration ifFalse: [ ^ self ].
	shouldRun := false.
	runProcess := nil.
	waitSemaphore := nil.
	onStoppedBlock ifNotNil: [ :callback | self executeViaStepRunner: [ callback value: aDelayBlock value value: aMaxStepsOrNil ] ]
]

{ #category : 'initialization' }
OPSimulationPlaybackRunner >> initialize [

	super initialize.
	shouldRun := false.
	runGeneration := 0.
	delayInMilliseconds := 1000.
	pendingStepSemaphores := IdentitySet new.
	stepRunner := [ :aBlock | aBlock value ].
	stepCycleWaiter := [ :elapsedMs :delayMs :aWaitSemaphore | aWaitSemaphore waitTimeoutMilliseconds: delayMs ].
	canContinueBlock := [ false ].
	stepBlock := [ ]
]

{ #category : 'testing' }
OPSimulationPlaybackRunner >> isRunning [

	^ shouldRun
]

{ #category : 'callbacks' }
OPSimulationPlaybackRunner >> onStarted: aTwoArgBlock [

	onStartedBlock := aTwoArgBlock
]

{ #category : 'callbacks' }
OPSimulationPlaybackRunner >> onStep: aZeroArgBlock [

	stepBlock := aZeroArgBlock
]

{ #category : 'callbacks' }
OPSimulationPlaybackRunner >> onStopped: aTwoArgBlock [

	onStoppedBlock := aTwoArgBlock
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> runLoopForGeneration: aGeneration delayBlock: aDelayBlock maxSteps: aMaxStepsOrNil waitSemaphore: aWaitSemaphore [

	| stepsExecuted |
	stepsExecuted := 0.
	[ self shouldContinueRun: aGeneration maxSteps: aMaxStepsOrNil executed: stepsExecuted ] whileTrue: [
			| stepStartMs elapsedMs |
			stepStartMs := Time millisecondClockValue.
			self executeViaStepRunner: [
				(self shouldContinueRun: aGeneration maxSteps: aMaxStepsOrNil executed: stepsExecuted) ifTrue: [ stepBlock value ] ].
			stepsExecuted := stepsExecuted + 1.
			(self shouldContinueRun: aGeneration maxSteps: aMaxStepsOrNil executed: stepsExecuted) ifTrue: [
					elapsedMs := Time millisecondsSince: stepStartMs.
					stepCycleWaiter value: elapsedMs value: aDelayBlock value value: aWaitSemaphore ] ]
]

{ #category : 'private - actions' }
OPSimulationPlaybackRunner >> shouldContinueRun: aGeneration maxSteps: aMaxStepsOrNil executed: aStepCount [

	^ shouldRun and: [
		  runGeneration = aGeneration and: [ canContinueBlock value and: [ aMaxStepsOrNil isNil or: [ aStepCount < aMaxStepsOrNil ] ] ] ]
]

{ #category : 'actions' }
OPSimulationPlaybackRunner >> start [

	self startWithDelayBlock: [ self delay ] maxSteps: nil
]

{ #category : 'actions' }
OPSimulationPlaybackRunner >> startWithDelayBlock: aDelayBlock maxSteps: aMaxStepsOrNil [

	| currentGeneration currentWaitSemaphore |
	shouldRun ifTrue: [ ^ self ].
	canContinueBlock value ifFalse: [ ^ self ].
	(aMaxStepsOrNil isNotNil and: [ aMaxStepsOrNil <= 0 ]) ifTrue: [ ^ self ].
	runGeneration := runGeneration + 1.
	currentGeneration := runGeneration.
	currentWaitSemaphore := Semaphore new.
	waitSemaphore := currentWaitSemaphore.
	shouldRun := true.
	onStartedBlock ifNotNil: [ :callback | callback value: aDelayBlock value value: aMaxStepsOrNil ].
	runProcess := [
		              [
			              self
				              runLoopForGeneration: currentGeneration
				              delayBlock: aDelayBlock
				              maxSteps: aMaxStepsOrNil
				              waitSemaphore: currentWaitSemaphore ] ensure: [
			              self finishRunGeneration: currentGeneration delayBlock: aDelayBlock maxSteps: aMaxStepsOrNil ] ] fork
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> stepCycleWaiter [

	^ stepCycleWaiter
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> stepCycleWaiter: aThreeArgBlock [

	stepCycleWaiter := aThreeArgBlock
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> stepDispatcher: aOneArgBlock [

	self stepRunner: [ :aBlock | self dispatchAndWait: aBlock using: aOneArgBlock ]
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> stepRunner [

	^ stepRunner
]

{ #category : 'accessing' }
OPSimulationPlaybackRunner >> stepRunner: aOneArgBlock [

	stepRunner := aOneArgBlock
]

{ #category : 'actions' }
OPSimulationPlaybackRunner >> stop [

	| activeSemaphore stoppedDelay |
	self cancelPendingStepWaits.
	shouldRun ifFalse: [ ^ self ].
	stoppedDelay := self delay.
	shouldRun := false.
	runGeneration := runGeneration + 1.
	runProcess := nil.
	activeSemaphore := waitSemaphore.
	waitSemaphore := nil.
	activeSemaphore ifNotNil: [ :semaphore | semaphore signal ].
	onStoppedBlock ifNotNil: [ :callback | callback value: stoppedDelay value: nil ]
]
