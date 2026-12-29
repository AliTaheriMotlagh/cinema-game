#import "SystemCalls.h"
#import <mach/mach.h>
#import <mach/mach_time.h>

BOOL SystemStartPlayer(AVAudioPlayerNode *node) {
    @try {
        if (node.engine == nil || !node.engine.isRunning) return NO;
        [node play];
        return YES;
    } @catch (NSException *problem) {
        NSLog(@"A player did not start: %@", problem.reason);
        return NO;
    }
}

BOOL SystemStartTogether(NSArray<AVAudioPlayerNode *> *nodes) {
    @try {
        for (AVAudioPlayerNode *node in nodes) if (node.engine == nil || !node.engine.isRunning) return NO;
        AVAudioTime *soon = [AVAudioTime timeWithHostTime:mach_absolute_time() + [AVAudioTime hostTimeForSeconds:0.025]];
        for (AVAudioPlayerNode *node in nodes) [node playAtTime:soon];
        return YES;
    } @catch (NSException *problem) {
        NSLog(@"The tracks did not start: %@", problem.reason);
        return NO;
    }
}

BOOL SystemTry(void (NS_NOESCAPE ^work)(void)) {
    @try {
        work();
        return YES;
    } @catch (NSException *problem) {
        NSLog(@"The sound engine refused: %@", problem.reason);
        return NO;
    }
}

NSInteger SystemMemoryInUse(void) {
    task_vm_info_data_t info;
    mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    kern_return_t status = task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count);
    return status == KERN_SUCCESS ? (NSInteger)(info.phys_footprint >> 20) : 0;
}
