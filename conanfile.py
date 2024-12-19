from conanbase import ConanBase


class IamConan(ConanBase):
    def package_info(self):
        self.cpp_info.libdirs = ["opt/bmc/apps/iam"]