#import "CSSettingsTableViewController.h"
#import <UIKit/UIKit.h>
#import "CSSettingTableViewCell.h"

@interface CSInputTextSettingsViewController : CSSettingsTableViewController <UIColorPickerViewControllerDelegate>

@property (nonatomic, strong) NSArray<CSSettingSection *> *sections;
@property (nonatomic, strong) UIColor *textColor;

@end
